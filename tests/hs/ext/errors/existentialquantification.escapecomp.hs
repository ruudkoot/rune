-- ExistentialQuantification: a comprehension whose expression gives out the type its generator's constructor
-- hides; GHC 9.4.7 refuses it too ("'a1' is a rigid type variable bound by a pattern with constructor ... in a
-- list comprehension").
module Main (main) where

data T = forall a. MkT a

xs = [x | MkT x <- [MkT (), MkT 'c']]

main :: IO ()
main = return ()
