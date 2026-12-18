-- Report 2010 5: a module name may be hierarchical, and a program's own module of a name the library has is the
-- program's: Data/Ratio.hs here is the module Data.Ratio this program imports, while the Prelude's Data.Ratio is
-- the library's (rhc's library has a module's identity under its own prefix, haskell2010:Data.Ratio).
module Main (main) where

import Data.Ratio (whose)

main :: IO ()
main = putStrLn whose >> print (toRational (0.75 :: Double))
