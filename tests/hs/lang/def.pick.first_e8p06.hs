-- Report 4.3.4 (E8's probe p06, as written): under default (Int, Float) an ambiguous Num picks Int, here 2^62 + 2^62,
-- which is 0 by Int's arithmetic modulo 2^63 (the haskell2010 roadmap's D21), where Integer would print 2^63; and
-- 1 / 3 picks Float, since Int is not an instance of Fractional.
module Main where
default (Int, Float)
main = do { print (2 ^ 62 + 2 ^ 62); print (1 / 3) }
