;;; Clinger r7rs-benchmarks: wc (string-port word/line/char count)
(import (scheme base) (scheme write))

(define sample-line
  "The quick brown fox jumps over the lazy dog 12345 alpha beta gamma.\n")

(define (make-corpus n)
  (let ((out (open-output-string)))
    (let loop ((i 0))
      (when (< i n)
        (write-string sample-line out)
        (loop (+ i 1))))
    (get-output-string out)))

(define corpus (make-corpus 400))

(define (wc-string str)
  (let ((p (open-input-string str)))
    (let loop ((nl 0) (nw 0) (nc 0) (inword #f))
      (let ((c (read-char p)))
        (cond ((eof-object? c)
               (close-port p)
               (list nl nw nc))
              ((char=? c #\newline)
               (loop (+ nl 1) nw (+ nc 1) #f))
              ((or (char=? c #\space) (char=? c #\tab))
               (loop nl nw (+ nc 1) #f))
              (else
               (loop nl (if inword nw (+ nw 1)) (+ nc 1) #t)))))))

(let ((res (wc-string corpus)))
  (display "wc=")
  (write res)
  (newline))
