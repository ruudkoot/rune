-- rows: N11
-- Report 2010 17.2: Data.Complex's export list prints `Complex(:+)`, which is no Haskell; rhc reads it as 17.4's code
-- has it, `Complex((:+))` (reading N11): the constructor is imported by name in an import list of the same form.
module Main (main) where

import Data.Complex (Complex((:+)), realPart, imagPart)

main :: IO ()
main = print (realPart z, imagPart z)
  where z = 1 :+ 2 :: Complex Double
