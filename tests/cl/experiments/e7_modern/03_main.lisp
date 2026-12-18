;;;; E7B Main (--extensions=modern, AMOP introspection + runtime EVAL)

(in-package :e7-mod-app)

(let* ((w (ops:make-widget 17))
       (nslots (length (mop:class-slots (find-class 'ops:widget))))
       (sum (ops:compute-ops 15))
       (ev (eval (list '+ (ops:widget-val w) nslots)))
       (ans (+ sum ev)))
  (format t "e7_modern=~D~%" ans))
