-- ExistentialQuantification: a `do` whose last statement gives out the type a constructor bound before it
-- hides; GHC 9.4.7 refuses it too ("'a' is a rigid type variable bound by a pattern with constructor ... in a
-- 'do' block").
module Main (main) where

data T = forall a. MkT a

get :: IO T
get = return (MkT ())

use = do
  MkT x <- get
  return x

main :: IO ()
main = return ()
