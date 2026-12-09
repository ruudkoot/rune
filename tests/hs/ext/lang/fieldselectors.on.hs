-- FieldSelectors on, as in every edition: a field is a function too, its
-- selector (2010's 3.15.1: "Field labels are used as selector functions.
-- When used as a variable, a field label serves as a function that
-- extracts the field from an object"), which NoFieldSelectors takes away
-- (nofieldselectors.selector in tests/hs/ext/errors). GHC 9.4.7 prints the
-- same.
module Main (main) where

data R = R { a :: Int }

main :: IO ()
main = print (a (R 1))
