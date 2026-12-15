-- The haskell2010 roadmap's M16 (D30): a program that imports Foreign.ForeignPtr and names nothing of it, whose main
-- runs under rtMain all the same: the criterion is the program's modules, not what its Core reaches.
module Main (main) where

import Foreign.ForeignPtr ()

main :: IO ()
main = putStrLn "main returns"
