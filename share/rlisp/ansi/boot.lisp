;;;; Minimal ANSI Common Lisp boot macros and core functions for rlisp (M9).

(in-package "COMMON-LISP")

(defmacro when (test &body forms)
  `(if ,test (progn ,@forms) nil))

(defmacro unless (test &body forms)
  `(if ,test nil (progn ,@forms)))

(defmacro cond (&rest clauses)
  (if (null clauses)
      nil
      (let ((clause (car clauses))
            (rest (cdr clauses)))
        (if (null (cdr clause))
            (let ((g (gensym "COND")))
              `(let ((,g ,(car clause)))
                 (if ,g ,g (cond ,@rest))))
            `(if ,(car clause)
                 (progn ,@(cdr clause))
                 (cond ,@rest))))))

(defmacro and (&rest forms)
  (cond ((null forms) t)
        ((null (cdr forms)) (car forms))
        (t `(if ,(car forms) (and ,@(cdr forms)) nil))))

(defmacro or (&rest forms)
  (cond ((null forms) nil)
        ((null (cdr forms)) (car forms))
        (t (let ((g (gensym "OR")))
             `(let ((,g ,(car forms)))
                (if ,g ,g (or ,@(cdr forms))))))))

(defmacro prog1 (first-form &body forms)
  (let ((g (gensym "PROG1")))
    `(let ((,g ,first-form))
       (progn ,@forms)
       ,g)))

(defmacro prog2 (first-form second-form &body forms)
  `(progn
     ,first-form
     (prog1 ,second-form ,@forms)))

(defmacro return (&optional result)
  `(return-from nil ,result))

(defmacro loop (&body body)
  (let ((tag (gensym "LOOP")))
    `(block nil
       (tagbody
          ,tag
          (progn ,@body)
          (go ,tag)))))

(defmacro multiple-value-bind (vars value-form &body body)
  (let ((rest-sym (gensym "MV-REST")))
    `(multiple-value-call
       (lambda (&optional ,@vars &rest ,rest-sym)
         (declare (ignore ,rest-sym))
         ,@body)
       ,value-form)))

(defmacro multiple-value-list (form)
  `(multiple-value-call #'list ,form))

(defmacro nth-value (n form)
  `(nth ,n (multiple-value-list ,form)))

(defmacro dolist ((var list-form &optional result-form) &body body)
  (let ((cur (gensym "DOLIST"))
        (start (gensym "START"))
        (end (gensym "END")))
    `(block nil
       (let ((,cur ,list-form)
             (,var nil))
         (tagbody
            (go ,end)
          ,start
            (setq ,var (car ,cur))
            (setq ,cur (cdr ,cur))
            (progn ,@body)
          ,end
            (if (null ,cur) nil (go ,start)))
         ,result-form))))

(defmacro dotimes ((var count-form &optional result-form) &body body)
  (let ((limit (gensym "LIMIT"))
        (start (gensym "START"))
        (end (gensym "END")))
    `(block nil
       (let ((,limit ,count-form)
             (,var 0))
         (tagbody
            (go ,end)
          ,start
            (progn ,@body)
            (setq ,var (1+ ,var))
          ,end
            (if (< ,var ,limit) (go ,start) nil))
         ,result-form))))

(defmacro case (keyform &rest clauses)
  (let ((k (gensym "CASE-KEY")))
    (labels ((expand-clauses (cs)
               (if (null cs)
                   nil
                   (let* ((cl (car cs))
                          (keys (car cl))
                          (body (cdr cl)))
                     (cond
                       ((or (eq keys 't) (eq keys 'otherwise))
                        `(progn ,@body))
                       ((consp keys)
                        `(if (or ,@(mapcar (lambda (x) `(eql ,k ',x)) keys))
                             (progn ,@body)
                             ,(expand-clauses (cdr cs))))
                       ((null keys)
                        (expand-clauses (cdr cs)))
                       (t
                        `(if (eql ,k ',keys)
                             (progn ,@body)
                             ,(expand-clauses (cdr cs)))))))))
      `(let ((,k ,keyform))
         ,(expand-clauses clauses)))))

(defmacro incf (place &optional (delta 1))
  `(setf ,place (+ ,place ,delta)))

(defmacro decf (place &optional (delta 1))
  `(setf ,place (- ,place ,delta)))

(defun first (x) (car x))
(defun second (x) (car (cdr x)))
(defun third (x) (car (cdr (cdr x))))
(defun fourth (x) (car (cdr (cdr (cdr x)))))
(defun rest (x) (cdr x))

(defun caar (x) (car (car x)))
(defun cadr (x) (car (cdr x)))
(defun cdar (x) (cdr (car x)))
(defun cddr (x) (cdr (cdr x)))
(defun caaar (x) (car (car (car x))))
(defun caadr (x) (car (car (cdr x))))
(defun cadar (x) (car (cdr (car x))))
(defun caddr (x) (car (cdr (cdr x))))
(defun cdaar (x) (cdr (car (car x))))
(defun cdadr (x) (cdr (car (cdr x))))
(defun cddar (x) (cdr (cdr (car x))))
(defun cdddr (x) (cdr (cdr (cdr x))))

(defun write-line (string &optional stream)
  (write-string string stream)
  (terpri stream)
  string)

(defun write-string (string &optional stream)
  (write-string string stream))

(defun write-char (character &optional stream)
  (write-char character stream))

(defun terpri (&optional stream)
  (terpri stream))

(defun fresh-line (&optional stream)
  (fresh-line stream))

(defun print (object &optional stream)
  (print object stream))

(defun prin1 (object &optional stream)
  (prin1 object stream))

(defun princ (object &optional stream)
  (princ object stream))

(in-package "COMMON-LISP-USER")
