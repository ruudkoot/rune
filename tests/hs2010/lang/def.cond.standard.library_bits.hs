-- rows: N9
-- Report 2010 4.3.4 and 15: Data.Bits's class Bits has Num as its superclass (T10:11629) and is a class of a standard
-- library, so a variable of (Bits a, Num a, Show a) is defaultable: shiftL 1 3 .|. 1 defaults to Integer and prints
-- 9, and 2^70 + 1 shows that it is Integer. GHC refuses the first as ambiguous (E1's probe n09a_default_bits), since
-- its Bits has no Num superclass; rhc follows the text (the haskell2010 roadmap's D20, M11).
module Main (main) where

import Data.Bits

main :: IO ()
main = do
  print (shiftL 1 3 .|. 1)
  print (shiftL 1 70 .|. 1)
