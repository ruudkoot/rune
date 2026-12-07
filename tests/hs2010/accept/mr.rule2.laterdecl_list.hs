-- Report 4.5.5, Rule 2: the Report's own example with List's genericLength, of type Num a => [b] -> a in 98 mode
-- (R48, the haskell2010 roadmap's D13a): len1's type variable is resolved to Rational by len2.
module Main (main) where

import Data.List as List

len1 = genericLength "Hello"
len2 = (2*len1) :: Rational

main :: IO ()
main = print len2
