-- RecordWildCards: `C {}` of another module has no fields for `..` to stand
-- for, whether rhc reads the module's source or its interface, as one of
-- this module's has not (recordwildcards.nofields.empty). GHC 9.4.7 refuses
-- it too ("The constructor has no labelled fields").
module Main (main) where

import A

f :: T -> Int
f C {..} = 1
f (D n) = n

main :: IO ()
main = print (f C)
