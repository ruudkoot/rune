-- Without KindSignatures a type in parentheses is a type, a tuple's or
-- `()` (4.1.2), and no kind is written in one. GHC 9.4.7 refuses it too.
module Main (main) where

three :: (Int :: *)
three = 3

main :: IO ()
main = print three
