;;;; E7A Package definitions (strict ANSI Common Lisp)

(defpackage :e7-math
  (:use :cl)
  (:export #:poly-eval #:sum-divmod #:factorial-acc))

(defpackage :e7-macros
  (:use :cl :e7-math)
  (:export #:with-scaled #:sum-polys))

(defpackage :e7-model
  (:use :cl)
  (:export #:metric-node #:make-metric-node #:metric-node-weight
           #:shape-item #:box-item #:ring-item
           #:item-score #:compute-total))

(defpackage :e7-app
  (:use :cl :e7-math :e7-macros :e7-model))
