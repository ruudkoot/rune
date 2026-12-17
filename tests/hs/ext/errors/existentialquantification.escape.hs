-- ExistentialQuantification: a function's clause gives out the type its constructor hides, which would escape
-- the pattern; GHC 9.4.7 refuses it too ("'a' is a rigid type variable bound by a pattern with constructor").
module Main (main) where

data T = forall a. MkT a

f (MkT x) = x

main :: IO ()
main = return ()
