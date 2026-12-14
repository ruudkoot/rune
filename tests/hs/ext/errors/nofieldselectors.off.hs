-- With FieldSelectors, 2010's own, a field and a function of one name are
-- two definitions of it (2010's 3.15.1: a selector "cannot conflict with
-- other top level bindings of the same name"), with D11's hint. GHC 9.4.7
-- refuses it too.
module Main (main) where

data Box = Box { size :: Int }

size :: [a] -> Int
size = length

main :: IO ()
main = print (size "abc")
