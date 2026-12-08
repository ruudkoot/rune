-- Report 2010 10.3: parse-error(t) closes no implicit block on grounds of fixity, so `do a == b == c` is a block
-- holding a == b == c, which fixity resolution (10.6) refuses, == being non-associative. 98's 9.3, which gave it the
-- parse (do { a == b }) == c, is gone: 98's deviation R1 (tests/hs/errors/lay.parseerror.fixity_refused) is 2010's
-- text.
module Main (main) where

f :: Bool -> Bool -> Bool -> Bool
f a b c = do a == b == c

main :: IO ()
main = return ()
