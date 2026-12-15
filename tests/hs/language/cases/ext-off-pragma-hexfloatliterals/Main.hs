{-# LANGUAGE Haskell2010, NoHexFloatLiterals #-}
-- HexFloatLiterals on by -X, off by the header, the last step: `0x1p4` is the
-- literal `0x1` applied to the variable `p4`, not in scope.
module Main (main) where

main :: IO ()
main = print (0x1p4 :: Double)
