;;; E5f: I/O & Unicode string processing kernel (string ports, wc, CaseFold)
(import (scheme base) (scheme char) (scheme write))

(define sample-line
  "The quick brown fox jumps over the lazy dog 12345 Fuß ΣΟΦΟΣ αβγ.\n")

(define (build-corpus n)
  (let ((out (open-output-string)))
    (let loop ((i 0))
      (when (< i n)
        (write-string sample-line out)
        (loop (+ i 1))))
    (get-output-string out)))

(define (wc-string str)
  (let ((p (open-input-string str)))
    (let loop ((nl 0) (nw 0) (nc 0) (inword #f))
      (let ((c (read-char p)))
        (cond ((eof-object? c)
               (close-port p)
               (+ (* nl 1000000) (* nw 1000) nc))
              ((char=? c #\newline)
               (loop (+ nl 1) nw (+ nc 1) #f))
              ((or (char=? c #\space) (char=? c #\tab))
               (loop nl nw (+ nc 1) #f))
              (else
               (loop nl (if inword nw (+ nw 1)) (+ nc 1) #t)))))))

(define (case-fold-loop n acc)
  (if (<= n 0)
      acc
      (let* ((s1 (string-foldcase "Fußball ΣΟΦΟΣ"))
             (s2 (string-downcase "ΑΒΓΔΕΖΗΘ Σ"))
             (s3 (string-upcase "straße"))
             (d (+ (string-length s1) (string-length s2) (string-length s3))))
        (case-fold-loop (- n 1) (+ acc d)))))

(let* ((corpus (build-corpus 400))
       (w (wc-string corpus))
       (cf (case-fold-loop 200 0))
       (chk (+ w cf)))
  (display "checksum=")
  (display chk)
  (newline))
