{-# LANGUAGE Haskell2010, NoImportQualifiedPost #-}
-- ImportQualifiedPost on by -X, off by the header, the last step.
module Main (main) where

import Char qualified as C

main :: IO ()
main = putStrLn (map C.toUpper "up")
