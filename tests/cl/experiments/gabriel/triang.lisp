;;;; Gabriel benchmark: triang (15-peg triangle solitaire board search)

(defvar *tri-board* (make-array 16 :initial-element 1))
(defvar *tri-sequence* (make-array 14 :initial-element 0))
(defvar *tri-a*
  (make-array 37 :initial-contents
              '(1 2 4 3 5 6 1 3 6 2 5 4 11 12 13 7 8 4 4 7 11 8 12 13 6 10 15 9 14 13 13 14 15 9 10 6 6)))
(defvar *tri-b*
  (make-array 37 :initial-contents
              '(2 4 7 5 8 9 3 6 10 5 9 8 12 13 14 8 9 5 2 4 7 5 8 9 3 6 10 5 9 8 12 13 14 8 9 5 5)))
(defvar *tri-c*
  (make-array 37 :initial-contents
              '(4 7 11 8 12 13 6 10 15 9 14 13 13 14 15 9 10 6 1 2 4 3 5 6 1 3 6 2 5 4 11 12 13 7 8 4 4)))
(defvar *tri-answers* nil)
(defvar *tri-count* 0)

(defun triang-last-position ()
  (do ((i 1 (1+ i)))
      ((= i 16) 0)
    (when (= 1 (aref *tri-board* i))
      (return i))))

(defun triang-try (i depth)
  (cond ((= depth 6)
         (let ((lp (triang-last-position)))
           (unless (member lp *tri-answers*)
             (push lp *tri-answers*))
           (incf *tri-count*)
           t))
        ((and (= 1 (aref *tri-board* (aref *tri-a* i)))
              (= 1 (aref *tri-board* (aref *tri-b* i)))
              (= 0 (aref *tri-board* (aref *tri-c* i))))
         (setf (aref *tri-board* (aref *tri-a* i)) 0
               (aref *tri-board* (aref *tri-b* i)) 0
               (aref *tri-board* (aref *tri-c* i)) 1
               (aref *tri-sequence* depth) i)
         (do ((j 0 (1+ j))
              (depth (1+ depth)))
             ((or (= j 36) (triang-try j depth)) nil))
         (setf (aref *tri-board* (aref *tri-a* i)) 1
               (aref *tri-board* (aref *tri-b* i)) 1
               (aref *tri-board* (aref *tri-c* i)) 0)
         nil)
        (t nil)))

(defun run-triang (i)
  (dotimes (k 16)
    (setf (aref *tri-board* k) 1))
  (setf (aref *tri-board* 5) 0
        *tri-answers* nil
        *tri-count* 0)
  (triang-try i 1)
  (+ *tri-count* (length *tri-answers*)))

(format t "triang=~D~%" (run-triang 22))
