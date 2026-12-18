-- BinaryLiterals off: `0b101` is the literal `0` applied to the variable
-- `b101` (2.5's integer has no binary form), which is not in scope.
-- GHC 9.4.7 refuses it too.
module Main (main) where

main :: IO ()
main = print (0b101 :: Int)
