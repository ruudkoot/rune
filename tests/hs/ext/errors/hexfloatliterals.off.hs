-- HexFloatLiterals off: `0x1p1` is the literal `0x1` applied to the
-- variable `p1` (2.5's float has no hexadecimal form), which is not in
-- scope.
-- GHC 9.4.7 refuses it too.
module Main (main) where

main :: IO ()
main = print (0x1p1 :: Double)
