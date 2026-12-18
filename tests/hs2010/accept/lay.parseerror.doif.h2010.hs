-- Report 2010 3.6 and 10.3: `do { if a ; then b ; else c }` is accepted, the semicolons before `then` and `else`
-- the conditional's own (DoAndIfThenElse), where Haskell 98 refuses it (tests/hs/errors/lay.parseerror.doif).
module Main (main) where

main :: IO ()
main = do { if True ; then print 1 ; else print 2 }
