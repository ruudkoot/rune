;;;; ANSI Common Lisp Chapter 8: Structures (M16).
;;;; Loaded after loop.lisp (expects control, setf, types, conses, arrays, sequences).
;;;; Keep this file 100% eval-free (no EVAL, LOAD, COMPILE, MACROEXPAND, READ).

(in-package "COMMON-LISP")

;;; ---- Primitive captures BEFORE any notinline declamations ----

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun %ds-prim-princ (x) (princ x))
  (defun %ds-prim-prin1 (x) (prin1 x))
  (defun %ds-prim-terpri () (terpri))
  (defun %ds-prim-write-to-string (x) (write-to-string x))
  (defun %ds-prim-prin1-to-string (x) (prin1-to-string x))
  (defun %ds-prim-princ-to-string (x) (princ-to-string x))
  (defun %ds-prim-vectorp (x) (vectorp x))
  (defun %ds-prim-arrayp (x) (arrayp x))

  (defvar *%ds-orig-vectorp* (fdefinition 'vectorp))
  (defvar *%ds-orig-arrayp* (fdefinition 'arrayp))
  (defvar *%ds-orig-simple-vector-p* (fdefinition 'simple-vector-p))
  (defvar *%ds-orig-equalp* (fdefinition 'equalp))
  (defvar *%ds-orig-typep* (fdefinition 'typep)))

(declaim (notinline
           equalp
           prin1 print princ terpri
           write-to-string prin1-to-string princ-to-string
           write-string write-char))

;;; ---- Compile-time + Runtime Structure Registry & Representation ----

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defvar *%struct-registry* nil)

  (defun %ds-memq (item list)
    (let ((cur list)
          (found nil))
      (tagbody
       lp
         (when (and (not found) (consp cur))
           (when (eq item (car cur))
             (setq found cur))
           (setq cur (cdr cur))
           (go lp)))
      found))

  (defun %ds-assq (key alist)
    (let ((cur alist)
          (found nil))
      (tagbody
       lp
         (when (and (not found) (consp cur))
           (when (and (consp (car cur)) (eq key (caar cur)))
             (setq found (car cur)))
           (setq cur (cdr cur))
           (go lp)))
      found))

  (defun %ds-assoc-eql (key alist)
    (let ((cur alist)
          (found nil))
      (tagbody
       lp
         (when (and (not found) (consp cur))
           (when (and (consp (car cur)) (eql key (caar cur)))
             (setq found (car cur)))
           (setq cur (cdr cur))
           (go lp)))
      found))

  (defun %ds-str-concat (&rest strs)
    (apply #'concatenate 'string strs))

  (defun %ds-to-string (x)
    (cond
      ((null x) "")
      ((stringp x) x)
      ((symbolp x) (symbol-name x))
      ((characterp x) (string x))
      (t (error "defstruct: expected symbol, character, or string"))))

  (defun %ds-intern (str)
    (intern str))

  (defun %ds-intern-keyword (str)
    (intern str "KEYWORD"))

  ;; Standard structure instance:
  ;; #(%__rlisp-struct-instance__ <name-sym> <slots-simple-vector>)
  (defun %struct-instance-p (x)
    ($struct-instance-p x))

  (defun %struct-type (x)
    (if (%compiled-runtime-p)
        ($raw-svref x 1)
        (%prim-svref x 1)))

  (defun %struct-slots (x)
    (if (%compiled-runtime-p)
        ($raw-svref x 2)
        (%prim-svref x 2)))

  ;; Descriptor layout (16-element simple-vector):
  ;; 0: tag '%__rlisp-struct-desc__
  ;; 1: name
  ;; 2: type-kind (:standard, :list, :vector)
  ;; 3: element-type (t or specialized)
  ;; 4: named-p
  ;; 5: initial-offset
  ;; 6: name-markers (alist of (idx . sym))
  ;; 7: total-slots
  ;; 8: parent (symbol or nil)
  ;; 9: ancestors (list of symbols, self first)
  ;; 10: slots (list of 6-elem slot-desc vectors: #(name keyword index initform type read-only-p))
  ;; 11: print-function
  ;; 12: print-object
  ;; 13: s-reader-ctor
  ;; 14: predicate
  ;; 15: copier

  (defun %ds-make-desc (name type-kind element-type named-p initial-offset
                             name-markers total-slots parent ancestors slots
                             print-function print-object s-reader-ctor
                             predicate copier)
    (let ((d (make-array 16)))
      (setf (svref d 0) '%__rlisp-struct-desc__)
      (setf (svref d 1) name)
      (setf (svref d 2) type-kind)
      (setf (svref d 3) element-type)
      (setf (svref d 4) named-p)
      (setf (svref d 5) initial-offset)
      (setf (svref d 6) name-markers)
      (setf (svref d 7) total-slots)
      (setf (svref d 8) parent)
      (setf (svref d 9) ancestors)
      (setf (svref d 10) slots)
      (setf (svref d 11) print-function)
      (setf (svref d 12) print-object)
      (setf (svref d 13) s-reader-ctor)
      (setf (svref d 14) predicate)
      (setf (svref d 15) copier)
      d))

  (defun %ds-desc-name (d) (svref d 1))
  (defun %ds-desc-type-kind (d) (svref d 2))
  (defun %ds-desc-element-type (d) (svref d 3))
  (defun %ds-desc-named-p (d) (svref d 4))
  (defun %ds-desc-initial-offset (d) (svref d 5))
  (defun %ds-desc-name-markers (d) (svref d 6))
  (defun %ds-desc-total-slots (d) (svref d 7))
  (defun %ds-desc-parent (d) (svref d 8))
  (defun %ds-desc-ancestors (d) (svref d 9))
  (defun %ds-desc-slots (d) (svref d 10))
  (defun %ds-desc-print-function (d) (svref d 11))
  (defun %ds-desc-print-object (d) (svref d 12))
  (defun %ds-desc-s-reader-ctor (d) (svref d 13))
  (defun %ds-desc-predicate (d) (svref d 14))
  (defun %ds-desc-copier (d) (svref d 15))

  (defun %ds-make-slot-desc (name keyword index initform type read-only-p)
    (let ((sd (make-array 6)))
      (setf (svref sd 0) name)
      (setf (svref sd 1) keyword)
      (setf (svref sd 2) index)
      (setf (svref sd 3) initform)
      (setf (svref sd 4) type)
      (setf (svref sd 5) read-only-p)
      sd))

  (defun %ds-slot-name (sd) (svref sd 0))
  (defun %ds-slot-keyword (sd) (svref sd 1))
  (defun %ds-slot-index (sd) (svref sd 2))
  (defun %ds-slot-initform (sd) (svref sd 3))
  (defun %ds-slot-type (sd) (svref sd 4))
  (defun %ds-slot-read-only-p (sd) (svref sd 5))

  (defun %ds-copy-slot-desc (sd)
    (%ds-make-slot-desc
      (svref sd 0) (svref sd 1) (svref sd 2)
      (svref sd 3) (svref sd 4) (svref sd 5)))

  (defun %ds-find-desc (name)
    (let ((cell (%ds-assq name *%struct-registry*)))
      (if cell (cdr cell) nil)))

  (defun %register-struct (name type-kind element-type named-p initial-offset
                                name-markers total-slots parent ancestors slots-meta
                                print-function print-object s-reader-ctor
                                predicate copier)
    (let* ((slot-descs
             (let ((acc nil))
               (dolist (sm slots-meta (nreverse acc))
                 (push (%ds-make-slot-desc
                         (svref sm 0) (svref sm 1) (svref sm 2)
                         (svref sm 3) (svref sm 4) (svref sm 5))
                       acc))))
           (desc (%ds-make-desc
                   name type-kind element-type named-p initial-offset
                   name-markers total-slots parent ancestors slot-descs
                   print-function print-object s-reader-ctor
                   predicate copier))
           (cell (%ds-assq name *%struct-registry*)))
      (if cell
          (rplacd cell desc)
          (setq *%struct-registry* (cons (cons name desc) *%struct-registry*)))
      name))

  (defun %struct-subtype-p (obj type-name)
    (and (%struct-instance-p obj)
         (let ((d (%ds-find-desc (%struct-type obj))))
           (and d (if (%ds-memq type-name (%ds-desc-ancestors d)) t nil)))))

  (defun %make-struct-instance (name slots-vec)
    (vector '%__rlisp-struct-instance__ name slots-vec))

  (defun %struct-slot-ref (obj expected-type idx)
    (unless (%struct-subtype-p obj expected-type)
      (error "Structure accessor called on incompatible object"))
    (svref (%struct-slots obj) idx))

  (defun %struct-slot-set (obj expected-type idx val)
    (unless (%struct-subtype-p obj expected-type)
      (error "Structure slot setter called on incompatible object"))
    (setf (svref (%struct-slots obj) idx) val)
    val)

  (defun %ds-list-struct-p (obj name-idx min-len expected-name)
    (when (listp obj)
      (let ((cur obj)
            (i 0)
            (marker-ok nil)
            (ok t))
        (tagbody
         lp
           (when (and ok (< i min-len))
             (if (consp cur)
                 (progn
                   (when (= i name-idx)
                     (when (eq (car cur) expected-name)
                       (setq marker-ok t)))
                   (setq cur (cdr cur))
                   (setq i (1+ i))
                   (go lp))
                 (setq ok nil))))
        (and ok marker-ok))))

  (defun %ds-list-slot-set (obj idx val)
    (rplaca (nthcdr idx obj) val)
    val)

  (defun %ds-vector-struct-p (obj name-idx min-len expected-name)
    (and (vectorp obj)
         (>= (length obj) min-len)
         (eq (aref obj name-idx) expected-name)))

  (defun %ds-plist-lookup (plist kw)
    ;; Returns (cons found-p val)
    (let ((cur plist)
          (res nil))
      (tagbody
       lp
         (when (consp cur)
           (if (eq (car cur) kw)
               (setq res (cons t (cadr cur)))
               (progn
                 (setq cur (cddr cur))
                 (go lp)))))
      res))

  (defun %make-struct-from-s-reader (type-name initargs)
    (when (eq type-name 'random-state)
      (let ((cell (%ds-plist-lookup initargs :state)))
        (if (and cell (stringp (cdr cell)) (fboundp '%make-random-state-from-string))
            (return-from %make-struct-from-s-reader
              (funcall (fdefinition '%make-random-state-from-string) (cdr cell)))
            (error "Invalid #S(RANDOM-STATE ...) literal"))))
    (let ((desc (%ds-find-desc type-name)))
      (unless desc
        (error "Unknown structure type in #S literal"))
      (let ((ctor (%ds-desc-s-reader-ctor desc)))
        (unless ctor
          (error "Structure type has no #S constructor"))
        (funcall ctor initargs))))

  (defun copy-structure (structure)
    (unless (%struct-instance-p structure)
      (error "copy-structure: argument is not a structure-object"))
    (%make-struct-instance
      (%struct-type structure)
      (copy-seq (%struct-slots structure))))

  ;;; ---- Disjointness, Equality & Type System Integration ----

  (defun vectorp (x)
    (if (%compiled-runtime-p)
        (vectorp x)
        (and (not (%struct-instance-p x))
             (funcall *%ds-orig-vectorp* x))))

  (defun arrayp (x)
    (if (%compiled-runtime-p)
        (arrayp x)
        (and (not (%struct-instance-p x))
             (funcall *%ds-orig-arrayp* x))))

  (defun simple-vector-p (x)
    (if (%compiled-runtime-p)
        (simple-vector-p x)
        (and (not (%struct-instance-p x))
             (funcall *%ds-orig-simple-vector-p* x))))

  (defun equalp (a b)
    (if (%compiled-runtime-p)
        (funcall *%ds-orig-equalp* a b)
        (cond
          ((%struct-instance-p a)
           (and (%struct-instance-p b)
                (eq (%struct-type a) (%struct-type b))
                (let* ((sa (%struct-slots a))
                       (sb (%struct-slots b))
                       (n (length sa))
                       (ok t))
                  (when (= n (length sb))
                    (dotimes (i n ok)
                      (unless (equalp (svref sa i) (svref sb i))
                        (setq ok nil)
                        (return nil)))))))
          ((%struct-instance-p b) nil)
          ((and (consp a) (consp b))
           (and (equalp (car a) (car b))
                (equalp (cdr a) (cdr b))))
          ((and (vectorp a) (vectorp b))
           (let ((n (length a)))
             (and (= n (length b))
                  (let ((ok t))
                    (dotimes (i n ok)
                      (unless (equalp (aref a i) (aref b i))
                        (setq ok nil)
                        (return nil)))))))
          ((and (arrayp a) (arrayp b))
           (and (equal (array-dimensions a) (array-dimensions b))
                (let ((n (array-total-size a))
                      (ok t))
                  (dotimes (i n ok)
                    (unless (equalp (row-major-aref a i) (row-major-aref b i))
                      (setq ok nil)
                      (return nil))))))
          ((and (hash-table-p a) (hash-table-p b))
           (and (eq (hash-table-test a) (hash-table-test b))
                (= (hash-table-count a) (hash-table-count b))
                (let ((ok t))
                  (maphash (lambda (k v)
                             (when ok
                               (multiple-value-bind (v2 present) (gethash k b)
                                 (unless (and present (equalp v v2))
                                   (setq ok nil)))))
                           a)
                  ok)))
          (t (funcall *%ds-orig-equalp* a b)))))

  (defun %ds-class-hierarchy-adapter (sym)
    (let ((d (%ds-find-desc sym)))
      (when (and d (eq (%ds-desc-type-kind d) :standard))
        (cons :structure (list (or (%ds-desc-parent d) 'structure-object))))))

  (defun %ds-typep-ext-adapter (obj ts env)
    (declare (ignore env))
    (when (%struct-instance-p obj)
      (cond
        ((eq ts 'structure-object) t)
        ((symbolp ts)
         (let ((d (%ds-find-desc (%struct-type obj))))
           (and d
                (eq (%ds-desc-type-kind d) :standard)
                (if (%ds-memq ts (%ds-desc-ancestors d)) t nil))))
        (t nil))))

  (defun %ds-type-of-ext-adapter (obj)
    (when (%struct-instance-p obj)
      (%struct-type obj)))

  (setq *%class-hierarchy-hook* #'%ds-class-hierarchy-adapter)
  (setq *%typep-ext-hook* #'%ds-typep-ext-adapter)
  (setq *%type-of-ext-hook* #'%ds-type-of-ext-adapter)

  (defun %ds-struct-typep (obj ts &optional env)
    (cond
      ((eq ts t) t)
      ((null ts) nil)
      ((eq ts 'atom) t)
      ((eq ts 'structure-object) t)
      ((symbolp ts)
       (cond
         ((%ds-memq ts '(array simple-array vector simple-vector
                         bit-vector simple-bit-vector string simple-string
                         base-string simple-base-string
                         sequence list cons null symbol keyword
                         number real rational integer fixnum bignum ratio
                         float single-float double-float short-float long-float
                         complex character base-char standard-char extended-char
                         function compiled-function hash-table package
                         pathname logical-pathname stream random-state
                         readtable standard-object))
          nil)
         ((let ((d (%ds-find-desc (%struct-type obj))))
            (and d (eq (%ds-desc-type-kind d) :standard)
                 (%ds-memq ts (%ds-desc-ancestors d))))
          t)
         (t
          (let ((dt (%ds-assq ts *%deftype-alist*)))
            (if dt
                (%ds-struct-typep obj (funcall (cdr dt) (list ts) env) env)
                nil)))))
      ((consp ts)
       (case (car ts)
         (and
          (let ((ok t))
            (dolist (sub (cdr ts) ok)
              (unless (%ds-struct-typep obj sub env)
                (setq ok nil)
                (return nil)))))
         (or
          (let ((ok nil))
            (dolist (sub (cdr ts) ok)
              (when (%ds-struct-typep obj sub env)
                (setq ok t)
                (return t)))))
         (not
          (not (%ds-struct-typep obj (cadr ts) env)))
         (satisfies
          (if (funcall (fdefinition (cadr ts)) obj) t nil))
         (member
          (let ((ok nil))
            (dolist (m (cdr ts) ok)
              (when (eql obj m)
                (setq ok t)
                (return t)))))
         (eql
          (eql obj (cadr ts)))
         ((cons array simple-array vector simple-vector
                bit-vector simple-bit-vector string simple-string
                base-string simple-base-string
                integer real rational float single-float double-float
                short-float long-float complex function values
                signed-byte unsigned-byte mod)
          nil)
         (otherwise
          (let ((dt (%ds-assq (car ts) *%deftype-alist*)))
            (if dt
                (%ds-struct-typep obj (funcall (cdr dt) ts env) env)
                nil)))))
      (t nil)))

  (defun typep (object type-specifier &optional environment)
    (if (%struct-instance-p object)
        (%ds-struct-typep object type-specifier environment)
        (funcall *%ds-orig-typep* object type-specifier environment)))

  ;;; ---- Structure & Stream-Aware Printer (#S(...) + :print-function/:print-object) ----

  (defun %ds-make-str-stream ()
    (let ((s (make-array 2)))
      (setf (svref s 0) '%__rlisp-str-stream__)
      (setf (svref s 1) nil)
      s))

  (defun %ds-str-stream-p (x)
    (and (%prim-vectorp x)
         (not (%prim-stringp x))
         (not (%prim-bit-vector-p x))
         (= (%prim-length x) 2)
         (eq (%prim-svref x 0) '%__rlisp-str-stream__)))

  (defun %ds-emit-str (str stream)
    (if (%ds-str-stream-p stream)
        (setf (svref stream 1) (cons str (svref stream 1)))
        (%ds-prim-princ str))
    str)

  (defun %ds-stream-result (s)
    (apply #'%ds-str-concat (nreverse (svref s 1))))

  (defun %ds-contains-struct-p (obj)
    (cond
      ((%struct-instance-p obj) t)
      ((consp obj)
       (or (%ds-contains-struct-p (car obj))
           (%ds-contains-struct-p (cdr obj))))
      ((and (funcall *%ds-orig-vectorp* obj)
            (not (stringp obj))
            (not (bit-vector-p obj)))
       (let ((n (length obj))
             (found nil))
         (dotimes (i n found)
           (when (%ds-contains-struct-p (aref obj i))
             (setq found t)
             (return t)))))
      (t nil)))

  (defun %ds-emit-char-array (str stream escape-p)
    (when escape-p (%ds-emit-str "\"" stream))
    (let ((n (length str)))
      (dotimes (i n)
        (let ((ch (aref str i)))
          (when (and escape-p (or (char= ch #\") (char= ch #\\)))
            (%ds-emit-str "\\" stream))
          (%ds-emit-str (make-string 1 :initial-element ch) stream))))
    (when escape-p (%ds-emit-str "\"" stream)))

  (defun %ds-format-obj (obj stream escape-p depth)
    (cond
      ((%struct-instance-p obj)
       (let ((desc (%ds-find-desc (%struct-type obj))))
         (cond
           ((and desc (%ds-desc-print-function desc))
            (funcall (%ds-desc-print-function desc) obj stream depth))
           ((and desc (%ds-desc-print-object desc))
            (funcall (%ds-desc-print-object desc) obj stream))
           (desc
            (%ds-emit-str "#S(" stream)
            (%ds-emit-str (symbol-name (%struct-type obj)) stream)
            (let ((slots-vec (%struct-slots obj)))
              (dolist (sd (%ds-desc-slots desc))
                (%ds-emit-str " :" stream)
                (%ds-emit-str (symbol-name (%ds-slot-name sd)) stream)
                (%ds-emit-str " " stream)
                (%ds-format-obj (svref slots-vec (%ds-slot-index sd))
                                stream escape-p (1+ depth))))
            (%ds-emit-str ")" stream))
           (t
            (%ds-emit-str "#<STRUCT " stream)
            (%ds-emit-str (symbol-name (%struct-type obj)) stream)
            (%ds-emit-str ">" stream)))))
      ((consp obj)
       (if (%ds-contains-struct-p obj)
           (progn
             (%ds-emit-str "(" stream)
             (let ((cur obj)
                   (first-p t))
               (tagbody
                lp
                  (when (consp cur)
                    (unless first-p (%ds-emit-str " " stream))
                    (setq first-p nil)
                    (%ds-format-obj (car cur) stream escape-p (1+ depth))
                    (setq cur (cdr cur))
                    (go lp)))
               (when cur
                 (%ds-emit-str " . " stream)
                 (%ds-format-obj cur stream escape-p (1+ depth))))
             (%ds-emit-str ")" stream))
           (%ds-emit-str (if escape-p
                             (%ds-prim-prin1-to-string obj)
                             (%ds-prim-princ-to-string obj))
                         stream)))
      ((stringp obj)
       (if (%prim-stringp obj)
           (%ds-emit-str (if escape-p
                             (%ds-prim-prin1-to-string obj)
                             (%ds-prim-princ-to-string obj))
                         stream)
           (%ds-emit-char-array obj stream escape-p)))
      ((and (funcall *%ds-orig-vectorp* obj)
            (not (bit-vector-p obj)))
       (if (%ds-contains-struct-p obj)
           (let ((n (length obj)))
             (%ds-emit-str "#(" stream)
             (dotimes (i n)
               (when (> i 0) (%ds-emit-str " " stream))
               (%ds-format-obj (aref obj i) stream escape-p (1+ depth)))
             (%ds-emit-str ")" stream))
           (%ds-emit-str (if escape-p
                             (%ds-prim-prin1-to-string obj)
                             (%ds-prim-princ-to-string obj))
                         stream)))
      (t
       (%ds-emit-str (if escape-p
                         (%ds-prim-prin1-to-string obj)
                         (%ds-prim-princ-to-string obj))
                     stream)))
    obj)

  (defun write-string (string &optional stream &key (start 0) end)
    (let ((sub (if (or (/= start 0) end)
                   (subseq string start (or end (length string)))
                   string)))
      (%ds-emit-str sub stream))
    string)

  (defun write-char (char &optional stream)
    (%ds-emit-str (string char) stream)
    char)

  (defun terpri (&optional stream)
    (if (%ds-str-stream-p stream)
        (%ds-emit-str (string #\Newline) stream)
        (%ds-prim-terpri))
    nil)

  (defun prin1 (obj &optional stream)
    (%ds-format-obj obj stream t 0)
    obj)

  (defun princ (obj &optional stream)
    (%ds-format-obj obj stream nil 0)
    obj)

  (defun print (obj &optional stream)
    (terpri stream)
    (prin1 obj stream)
    (%ds-emit-str " " stream)
    obj)

  (defun prin1-to-string (obj)
    (if (%ds-contains-struct-p obj)
        (let ((s (%ds-make-str-stream)))
          (%ds-format-obj obj s t 0)
          (%ds-stream-result s))
        (%ds-prim-prin1-to-string obj)))

  (defun princ-to-string (obj)
    (if (%ds-contains-struct-p obj)
        (let ((s (%ds-make-str-stream)))
          (%ds-format-obj obj s nil 0)
          (%ds-stream-result s))
        (%ds-prim-princ-to-string obj)))

  (defun write-to-string (obj &key (escape t))
    (if (or (%ds-contains-struct-p obj) (not escape))
        (let ((s (%ds-make-str-stream)))
          (%ds-format-obj obj s escape 0)
          (%ds-stream-result s))
        (%ds-prim-write-to-string obj)))

  ;;; ---- DEFSTRUCT Macro Expansion Helpers ----

  (defun %ds-find-slot-by-name (slots sym)
    (let ((target (symbol-name sym))
          (found nil))
      (dolist (sd slots found)
        (when (string= (symbol-name (%ds-slot-name sd)) target)
          (setq found sd)
          (return sd)))))

  (defun %ds-parse-slot-spec (spec default-ro-p)
    ;; Returns (list slot-name initform type read-only-p)
    (if (symbolp spec)
        (list spec nil t default-ro-p)
        (progn
          (unless (and (consp spec) (symbolp (car spec)))
            (error "defstruct: invalid slot specification"))
          (let ((sname (car spec))
                (rest (cdr spec))
                (initform nil)
                (stype t)
                (ro default-ro-p)
                (seen-type nil)
                (seen-ro nil))
            (when (consp rest)
              (setq initform (car rest))
              (setq rest (cdr rest)))
            (tagbody
             lp
               (when (consp rest)
                 (unless (consp (cdr rest))
                   (error "defstruct: odd number of slot option arguments"))
                 (let ((kw (car rest))
                       (val (cadr rest)))
                   (case kw
                     (:type
                      (when seen-type
                        (error "defstruct: duplicate :TYPE slot option"))
                      (setq seen-type t)
                      (setq stype val))
                     (:read-only
                      (when seen-ro
                        (error "defstruct: duplicate :READ-ONLY slot option"))
                      (setq seen-ro t)
                      (setq ro (if val t nil)))
                     (otherwise
                      (error "defstruct: unknown slot option"))))
                 (setq rest (cddr rest))
                 (go lp)))
            (list sname initform stype ro)))))

  (defun %ds-parse-include-override (sd spec)
    ;; sd is a copied slot-desc from parent; spec is sym or (sym [initform] {:type tp | :read-only ro}*)
    (if (symbolp spec)
        sd
        (let ((rest (cdr spec))
              (parent-ro (%ds-slot-read-only-p sd))
              (seen-type nil)
              (seen-ro nil))
          (when (consp rest)
            (setf (svref sd 3) (car rest))
            (setq rest (cdr rest)))
          (tagbody
           lp
             (when (consp rest)
               (unless (consp (cdr rest))
                 (error "defstruct: odd number of :INCLUDE slot option arguments"))
               (let ((kw (car rest))
                     (val (cadr rest)))
                 (case kw
                   (:type
                    (when seen-type
                      (error "defstruct: duplicate :TYPE in :INCLUDE slot"))
                    (setq seen-type t)
                    (setf (svref sd 4) val))
                   (:read-only
                    (when seen-ro
                      (error "defstruct: duplicate :READ-ONLY in :INCLUDE slot"))
                    (setq seen-ro t)
                    (when (and parent-ro (not val))
                      (error "defstruct: cannot override :READ-ONLY T slot with :READ-ONLY NIL"))
                    (setf (svref sd 5) (if val t nil)))
                   (otherwise
                    (error "defstruct: unknown :INCLUDE slot option"))))
               (setq rest (cddr rest))
               (go lp)))
          sd)))

  (defun %ds-gen-alloc-form (struct-name slots type-kind element-type name-markers total-slots slot-val-alist)
    (cond
      ((eq type-kind :standard)
       (let ((vec-sym (gensym "SLOTS")))
         `(let ((,vec-sym (make-array ,total-slots)))
            ,@(let ((sets nil))
                (dolist (sd slots (nreverse sets))
                  (let ((expr (cdr (%ds-assq sd slot-val-alist))))
                    (push `(setf (svref ,vec-sym ,(%ds-slot-index sd)) ,expr) sets))))
            (%make-struct-instance ',struct-name ,vec-sym))))
      ((eq type-kind :list)
       (let ((cells nil))
         (dotimes (i total-slots)
           (let ((marker (%ds-assoc-eql i name-markers))
                 (slot-expr nil)
                 (found-slot nil))
             (dolist (sd slots)
               (when (= (%ds-slot-index sd) i)
                 (setq found-slot t)
                 (setq slot-expr (cdr (%ds-assq sd slot-val-alist)))
                 (return)))
             (cond
               (marker (push `',(cdr marker) cells))
               (found-slot (push slot-expr cells))
               (t (push 'nil cells)))))
         `(list ,@(nreverse cells))))
      (t
       (let ((vec-sym (gensym "VEC")))
         `(let ((,vec-sym (make-array ,total-slots :element-type ',element-type)))
            ,@(let ((sets nil))
                (dolist (m name-markers)
                  (push `(setf (aref ,vec-sym ,(car m)) ',(cdr m)) sets))
                (dolist (sd slots)
                  (let ((expr (cdr (%ds-assq sd slot-val-alist))))
                    (push `(setf (aref ,vec-sym ,(%ds-slot-index sd)) ,expr) sets)))
                (nreverse sets))
            ,vec-sym)))))

  (defun %ds-gen-std-ctor (ctor-name struct-name slots type-kind element-type name-markers total-slots)
    (let ((key-params nil)
          (slot-val-alist nil))
      (dolist (sd slots)
        (let* ((param-sym (gensym (symbol-name (%ds-slot-name sd))))
               (kw (%ds-slot-keyword sd)))
          (push `((,kw ,param-sym) ,(%ds-slot-initform sd)) key-params)
          (push (cons sd param-sym) slot-val-alist)))
      `(progn
         (defun ,ctor-name ,(if key-params `(&key ,@(nreverse key-params)) nil)
           ,(%ds-gen-alloc-form struct-name slots type-kind element-type
                                name-markers total-slots (nreverse slot-val-alist)))
         (%set-fdef-entry ',ctor-name (function ,ctor-name))
         (%clear-fmakunbound ',ctor-name))))

  (defun %ds-gen-boa-ctor (ctor-name boa-ll struct-name slots type-kind element-type name-markers total-slots)
    (let ((new-ll nil)
          (bound-alist nil) ;; slot-desc -> expr (either param sym or nil for bare &aux)
          (sec :req))
      (dolist (item boa-ll)
        (cond
          ((eq item '&optional) (setq sec :opt) (push item new-ll))
          ((eq item '&rest) (setq sec :rest) (push item new-ll))
          ((eq item '&key) (setq sec :key) (push item new-ll))
          ((eq item '&allow-other-keys) (push item new-ll))
          ((eq item '&aux) (setq sec :aux) (push item new-ll))
          (t
           (case sec
             (:req
              (unless (symbolp item)
                (error "defstruct: invalid required BOA parameter"))
              (push item new-ll)
              (let ((sd (%ds-find-slot-by-name slots item)))
                (when sd (push (cons sd item) bound-alist))))
             (:opt
              (let* ((var (if (consp item) (car item) item))
                     (has-init (and (consp item) (consp (cdr item))))
                     (init (if has-init (cadr item) nil))
                     (has-sv (and (consp item) (consp (cdr item)) (consp (cddr item))))
                     (sv (if has-sv (caddr item) nil))
                     (sd (%ds-find-slot-by-name slots var))
                     (eff-init (if has-init init (if sd (%ds-slot-initform sd) nil))))
                (push (if has-sv (list var eff-init sv) (list var eff-init)) new-ll)
                (when sd (push (cons sd var) bound-alist))))
             (:rest
              (unless (symbolp item)
                (error "defstruct: invalid &REST BOA parameter"))
              (push item new-ll)
              (let ((sd (%ds-find-slot-by-name slots item)))
                (when sd (push (cons sd item) bound-alist))))
             (:key
              (let* ((head (if (consp item) (car item) item))
                     (var (if (consp head) (cadr head) head))
                     (has-init (and (consp item) (consp (cdr item))))
                     (init (if has-init (cadr item) nil))
                     (has-sv (and (consp item) (consp (cdr item)) (consp (cddr item))))
                     (sv (if has-sv (caddr item) nil))
                     (sd (%ds-find-slot-by-name slots var))
                     (eff-init (if has-init init (if sd (%ds-slot-initform sd) nil))))
                (push (if has-sv (list head eff-init sv) (list head eff-init)) new-ll)
                (when sd (push (cons sd var) bound-alist))))
             (:aux
              (let* ((var (if (consp item) (car item) item))
                     (has-init (and (consp item) (consp (cdr item))))
                     (init (if has-init (cadr item) nil))
                     (sd (%ds-find-slot-by-name slots var)))
                (if has-init
                    (progn
                      (push (list var init) new-ll)
                      (when sd (push (cons sd var) bound-alist)))
                    (progn
                      (push (list var nil) new-ll)
                      (when sd (push (cons sd nil) bound-alist))))))))))
      (let ((slot-val-alist nil))
        (dolist (sd slots)
          (let ((entry (%ds-assq sd bound-alist)))
            (push (cons sd (if entry (cdr entry) (%ds-slot-initform sd)))
                  slot-val-alist)))
        `(progn
           (defun ,ctor-name ,(nreverse new-ll)
             ,(%ds-gen-alloc-form struct-name slots type-kind element-type
                                  name-markers total-slots (nreverse slot-val-alist)))
           (%set-fdef-entry ',ctor-name (function ,ctor-name))
           (%clear-fmakunbound ',ctor-name)))))

  (defun %ds-gen-s-reader-ctor (struct-name slots type-kind element-type name-markers total-slots)
    (let ((plist-sym (gensym "PLIST"))
          (bindings nil)
          (slot-val-alist nil))
      (dolist (sd slots)
        (let ((var-sym (gensym "SVAL"))
              (hit-sym (gensym "HIT")))
          (push `(,var-sym (let ((,hit-sym (%ds-plist-lookup ,plist-sym ',(%ds-slot-keyword sd))))
                             (if ,hit-sym (cdr ,hit-sym) ,(%ds-slot-initform sd))))
                bindings)
          (push (cons sd var-sym) slot-val-alist)))
      `(lambda (,plist-sym)
         (let* ,(nreverse bindings)
           ,(%ds-gen-alloc-form struct-name slots type-kind element-type
                                name-markers total-slots (nreverse slot-val-alist))))))

  (defun %ds-fn-expr (fn-spec)
    (cond
      ((null fn-spec) nil)
      ((and (consp fn-spec) (eq (car fn-spec) 'lambda)) fn-spec)
      ((symbolp fn-spec)
       `(lambda (&rest %ds-pf-args)
          (apply (function ,fn-spec) %ds-pf-args)))
      ((and (consp fn-spec) (eq (car fn-spec) 'function)
            (consp (cdr fn-spec)) (symbolp (cadr fn-spec)) (null (cddr fn-spec)))
       `(lambda (&rest %ds-pf-args)
          (apply ,fn-spec %ds-pf-args)))
      (t fn-spec)))

  (defun %ds-expand-defstruct (name-and-options body)
    (let* ((name (if (consp name-and-options) (car name-and-options) name-and-options))
           (options (if (consp name-and-options) (cdr name-and-options) nil)))
      (unless (and (symbolp name) (not (null name)) (not (eq name t)))
        (error "defstruct: structure name must be a non-boolean symbol"))
      (let ((doc-string nil)
            (slot-specs body)
            (conc-name-set nil)
            (conc-name (%ds-str-concat (symbol-name name) "-"))
            (ctor-specs nil)
            (ctor-nil-seen nil)
            (copier-set nil)
            (copier-name (%ds-intern (%ds-str-concat "COPY-" (symbol-name name))))
            (pred-set nil)
            (pred-name nil)
            (include-spec nil)
            (print-fn-set nil)
            (print-fn nil)
            (print-obj-set nil)
            (print-obj nil)
            (type-set nil)
            (type-kind :standard)
            (element-type t)
            (named-p nil)
            (offset-set nil)
            (initial-offset 0))
        (declare (ignore doc-string))
        (when (and (consp slot-specs) (stringp (car slot-specs)))
          (setq doc-string (car slot-specs))
          (setq slot-specs (cdr slot-specs)))
        ;; Parse class options
        (dolist (opt options)
          (let ((kw (if (consp opt) (car opt) opt))
                (args (if (consp opt) (cdr opt) nil)))
            (case kw
              (:conc-name
               (when conc-name-set (error "defstruct: duplicate :CONC-NAME option"))
               (setq conc-name-set t)
               (setq conc-name (if (or (null args) (null (car args))) nil (%ds-to-string (car args)))))
              (:constructor
               (cond
                 ((null args)
                  (push (list (%ds-intern (%ds-str-concat "MAKE-" (symbol-name name))) nil nil)
                        ctor-specs))
                 ((null (car args))
                  (setq ctor-nil-seen t))
                 ((null (cdr args))
                  (push (list (car args) nil nil) ctor-specs))
                 (t
                  (push (list (car args) t (cadr args)) ctor-specs))))
              (:copier
               (when copier-set (error "defstruct: duplicate :COPIER option"))
               (setq copier-set t)
               (when (consp args)
                 (setq copier-name (car args))))
              (:predicate
               (when pred-set (error "defstruct: duplicate :PREDICATE option"))
               (setq pred-set t)
               (setq pred-name (if (null args)
                                   (%ds-intern (%ds-str-concat (symbol-name name) "-P"))
                                   (car args))))
              (:include
               (when include-spec (error "defstruct: duplicate :INCLUDE option"))
               (when (null args) (error "defstruct: :INCLUDE requires a structure name"))
               (setq include-spec args))
              (:print-function
               (when print-fn-set (error "defstruct: duplicate :PRINT-FUNCTION option"))
               (when print-obj-set (error "defstruct: cannot combine :PRINT-FUNCTION and :PRINT-OBJECT"))
               (setq print-fn-set t)
               (setq print-fn (if (consp args) (car args) nil)))
              (:print-object
               (when print-obj-set (error "defstruct: duplicate :PRINT-OBJECT option"))
               (when print-fn-set (error "defstruct: cannot combine :PRINT-FUNCTION and :PRINT-OBJECT"))
               (setq print-obj-set t)
               (setq print-obj (if (consp args) (car args) nil)))
              (:type
               (when type-set (error "defstruct: duplicate :TYPE option"))
               (when (null args) (error "defstruct: :TYPE requires an argument"))
               (setq type-set t)
               (let ((ts (car args)))
                 (cond
                   ((eq ts 'list) (setq type-kind :list) (setq element-type t))
                   ((eq ts 'vector) (setq type-kind :vector) (setq element-type t))
                   ((and (consp ts) (eq (car ts) 'vector) (consp (cdr ts)) (null (cddr ts)))
                    (setq type-kind :vector)
                    (setq element-type (cadr ts)))
                   (t (error "defstruct: unsupported :TYPE specifier")))))
              (:named
               (setq named-p t))
              (:initial-offset
               (when offset-set (error "defstruct: duplicate :INITIAL-OFFSET option"))
               (when (null args) (error "defstruct: :INITIAL-OFFSET requires an integer"))
               (setq offset-set t)
               (setq initial-offset (car args))
               (unless (and (integerp initial-offset) (>= initial-offset 0))
                 (error "defstruct: :INITIAL-OFFSET must be a non-negative integer")))
              (otherwise
               (error "defstruct: unknown option")))))
        (when (and offset-set (eq type-kind :standard))
          (error "defstruct: :INITIAL-OFFSET requires :TYPE"))
        (unless pred-set
          (setq pred-name
                (if (or (eq type-kind :standard) named-p)
                    (%ds-intern (%ds-str-concat (symbol-name name) "-P"))
                    nil)))
        (when (and (not (eq type-kind :standard)) (not named-p) pred-name)
          (error "defstruct: :PREDICATE cannot be used with an unnamed :TYPE structure"))
        (when (and (eq type-kind :vector) named-p (not (subtypep 'symbol element-type)))
          (error 'simple-error :format-control "defstruct: :NAMED vector element-type cannot hold symbols"))
        (when (and (null ctor-specs) (not ctor-nil-seen))
          (push (list (%ds-intern (%ds-str-concat "MAKE-" (symbol-name name))) nil nil)
                ctor-specs))
        (setq ctor-specs (nreverse ctor-specs))
        ;; Resolve :include and slots
        (let* ((parent-name (if include-spec (car include-spec) nil))
               (parent-desc (when parent-name
                              (or (%ds-find-desc parent-name)
                                  (error "defstruct: unknown :INCLUDE structure"))))
               (ancestors (if parent-desc
                              (cons name (%ds-desc-ancestors parent-desc))
                              (list name)))
               (all-slots nil)
               (name-markers (if parent-desc
                                 (copy-list (%ds-desc-name-markers parent-desc))
                                 nil))
               (cur-idx (if parent-desc (%ds-desc-total-slots parent-desc) 0))
               (own-name-idx nil))
          (when parent-desc
            (unless (eq type-kind (%ds-desc-type-kind parent-desc))
              (error "defstruct: :INCLUDE structure :TYPE mismatch"))
            (dolist (psd (%ds-desc-slots parent-desc))
              (push (%ds-copy-slot-desc psd) all-slots))
            (setq all-slots (nreverse all-slots))
            (dolist (ov (cdr include-spec))
              (let* ((ov-name (if (consp ov) (car ov) ov))
                     (sd (%ds-find-slot-by-name all-slots ov-name)))
                (unless sd
                  (error "defstruct: :INCLUDE slot not found in parent structure"))
                (%ds-parse-include-override sd ov))))
          (setq cur-idx (+ cur-idx initial-offset))
          (when (and (not (eq type-kind :standard)) named-p)
            (setq own-name-idx cur-idx)
            (setq name-markers (append name-markers (list (cons own-name-idx name))))
            (setq cur-idx (1+ cur-idx)))
          (dolist (ss slot-specs)
            (let* ((parsed (%ds-parse-slot-spec ss nil))
                   (sname (car parsed))
                   (initform (cadr parsed))
                   (stype (caddr parsed))
                   (ro (cadddr parsed)))
              (when (%ds-find-slot-by-name all-slots sname)
                (error "defstruct: duplicate slot name"))
              (let ((sd (%ds-make-slot-desc
                          sname
                          (%ds-intern-keyword (symbol-name sname))
                          cur-idx
                          initform
                          stype
                          ro)))
                (setq all-slots (append all-slots (list sd)))
                (setq cur-idx (1+ cur-idx)))))
          (let* ((total-slots cur-idx)
                 (slots-meta-form
                   `(list ,@(let ((ms nil))
                              (dolist (sd all-slots (nreverse ms))
                                (push `(vector ',(%ds-slot-name sd)
                                               ',(%ds-slot-keyword sd)
                                               ,(%ds-slot-index sd)
                                               ',(%ds-slot-initform sd)
                                               ',(%ds-slot-type sd)
                                               ,(%ds-slot-read-only-p sd))
                                      ms)))))
                 (pf-form (cond
                            (print-fn-set (%ds-fn-expr print-fn))
                            ((and (not print-obj-set) parent-desc (%ds-desc-print-function parent-desc))
                             `(%ds-desc-print-function (%ds-find-desc ',parent-name)))
                            (t nil)))
                 (po-form (cond
                            (print-obj-set (%ds-fn-expr print-obj))
                            ((and (not print-fn-set) parent-desc (%ds-desc-print-object parent-desc))
                             `(%ds-desc-print-object (%ds-find-desc ',parent-name)))
                            (t nil)))
                 (s-ctor-form (%ds-gen-s-reader-ctor
                                name all-slots type-kind element-type
                                name-markers total-slots))
                 (ctor-forms
                   (let ((fs nil))
                     (dolist (cs ctor-specs (nreverse fs))
                       (let ((cname (car cs))
                             (is-boa (cadr cs))
                             (boa-ll (caddr cs)))
                         (push (if is-boa
                                   (%ds-gen-boa-ctor cname boa-ll name all-slots type-kind
                                                     element-type name-markers total-slots)
                                   (%ds-gen-std-ctor cname name all-slots type-kind
                                                     element-type name-markers total-slots))
                               fs)))))
                 (pred-form
                   (when pred-name
                     (let ((arg (gensym "OBJ")))
                       `(progn
                          (defun ,pred-name (,arg)
                            ,(cond
                               ((eq type-kind :standard)
                                `(%struct-subtype-p ,arg ',name))
                               ((eq type-kind :list)
                                `(%ds-list-struct-p ,arg ,own-name-idx ,total-slots ',name))
                               (t
                                `(%ds-vector-struct-p ,arg ,own-name-idx ,total-slots ',name))))
                          (%set-fdef-entry ',pred-name (function ,pred-name))
                          (%clear-fmakunbound ',pred-name)))))
                 (copier-form
                   (when copier-name
                     (let ((arg (gensym "OBJ")))
                       `(progn
                          (defun ,copier-name (,arg)
                            ,(cond
                               ((eq type-kind :standard) `(copy-structure ,arg))
                               ((eq type-kind :list) `(copy-list ,arg))
                               (t `(copy-seq ,arg))))
                          (%set-fdef-entry ',copier-name (function ,copier-name))
                          (%clear-fmakunbound ',copier-name)))))
                 (accessor-forms
                   (let ((fs nil))
                     (dolist (sd all-slots (nreverse fs))
                       (let ((acc-name (if (null conc-name)
                                           (%ds-slot-name sd)
                                           (%ds-intern (%ds-str-concat conc-name (symbol-name (%ds-slot-name sd))))))
                             (idx (%ds-slot-index sd))
                             (obj (gensym "OBJ"))
                             (val (gensym "VAL")))
                         (push `(progn
                                  (defun ,acc-name (,obj)
                                    ,(cond
                                       ((eq type-kind :standard)
                                        `(%struct-slot-ref ,obj ',name ,idx))
                                       ((eq type-kind :list)
                                        `(nth ,idx ,obj))
                                       (t
                                        `(aref ,obj ,idx))))
                                  (%set-fdef-entry ',acc-name (function ,acc-name))
                                  (%clear-fmakunbound ',acc-name))
                               fs)
                         (unless (%ds-slot-read-only-p sd)
                           (push `(progn
                                    (defun (setf ,acc-name) (,val ,obj)
                                      ,(cond
                                         ((eq type-kind :standard)
                                          `(%struct-slot-set ,obj ',name ,idx ,val))
                                         ((eq type-kind :list)
                                          `(%ds-list-slot-set ,obj ,idx ,val))
                                         (t
                                          `(setf (aref ,obj ,idx) ,val))))
                                    (%set-fdef-entry '(setf ,acc-name) (function (setf ,acc-name)))
                                    (%clear-fmakunbound '(setf ,acc-name)))
                                 fs)))))))
            `(progn
               (eval-when (:compile-toplevel :load-toplevel :execute)
                 (%register-struct
                   ',name ',type-kind ',element-type ,named-p ,initial-offset
                   ',name-markers ,total-slots ',parent-name ',ancestors
                   ,slots-meta-form
                   ,pf-form ,po-form ,s-ctor-form
                   ',pred-name ',copier-name))
               ,@(when pred-form (list pred-form))
               ,@(when copier-form (list copier-form))
               ,@ctor-forms
               ,@accessor-forms
               ',name))))))

  (defmacro defstruct (name-and-options &body slot-descriptions)
    (%ds-expand-defstruct name-and-options slot-descriptions))

  (%set-fdef-entry 'copy-structure #'copy-structure)
  (%set-fdef-entry 'vectorp #'vectorp)
  (%set-fdef-entry 'arrayp #'arrayp)
  (%set-fdef-entry 'simple-vector-p #'simple-vector-p)
  (%set-fdef-entry 'equalp #'equalp)
  (%set-fdef-entry 'typep #'typep)
  (%set-fdef-entry 'write-string #'write-string)
  (%set-fdef-entry 'write-char #'write-char)
  (%set-fdef-entry 'terpri #'terpri)
  (%set-fdef-entry 'prin1 #'prin1)
  (%set-fdef-entry 'princ #'princ)
  (%set-fdef-entry 'print #'print)
  (%set-fdef-entry 'write-to-string #'write-to-string)
  (%set-fdef-entry 'prin1-to-string #'prin1-to-string)
  (%set-fdef-entry 'princ-to-string #'princ-to-string))

(in-package "COMMON-LISP-USER")
