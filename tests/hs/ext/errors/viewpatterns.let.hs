-- The views of a group of bindings name no variable of the group: each
-- declaration is self-contained (view_patterns.rst, the docs' example).
-- GHC 9.4.7 refuses it too: "Variable not in scope: x".
module Main (main) where

main :: IO ()
main = print (let { (x -> y) = id; (y -> x) = id } in x 1 :: Int)
