;;;; E7B Package definitions (--extensions=modern: PLN + AMOP)

(defpackage :e7-mod-ops
  (:use :cl)
  (:export #:widget #:make-widget #:widget-val #:compute-ops))

(defpackage :e7-mod-app
  (:use :cl)
  (:local-nicknames (:ops :e7-mod-ops)
                    (:mop :rlisp-mop)))
