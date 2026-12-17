-- Report 2010 5: a module name is one identifier of a flat namespace, the dots in it a convention: two modules named
-- Data.A in one program, one of them in the file of Data.B.
module Main (main) where

import Data.A
import Data.B

main :: IO ()
main = print (x, y)
