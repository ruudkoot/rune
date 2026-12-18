-- A program of Haskell 2010 that imports no module of Foreign.*: under every profile (--ffi-profile; the haskell2010
-- roadmap's M16b) it takes each of the library's units from bin/rhc's snapshot, and compiles to the same bytes.
module Main (main) where

import Data.Char (toUpper)
import Data.List (sort)

main :: IO ()
main = putStrLn (map toUpper (unwords (sort ["profile", "every", "under"])))
