-- Report 2010 4.3.4 and 37: Foreign.Storable's class Storable is a class of a standard library with no instance at
-- Integer (T10:15886-15900), so a variable of (Num a, Storable a, Show a) defaults past Integer to Double (the
-- haskell2010 roadmap's D20, M11), run since M16a brought Foreign.Storable. GHC 9.4.7 refuses it as ambiguous:
-- Storable is not among the classes its defaulting takes.
module Main (main) where

import Foreign.Storable (Storable, sizeOf)

twice :: (Num a, Storable a) => a -> (a, Int)
twice x = (x + x, sizeOf x)

main :: IO ()
main = print (twice 3)
