-- NoFieldSelectors: a field is no function, and its name alone in an
-- expression names no value; FieldSelectors on, 2010's own, gives it
-- (fieldselectors.on in tests/hs/ext/lang). GHC 9.4.7 refuses it too.
module Main (main) where

data R = R { a :: Int }

main :: IO ()
main = print (a (R 1))
