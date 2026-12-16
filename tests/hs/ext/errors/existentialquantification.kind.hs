-- ExistentialQuantification: a hidden type of kind * -> *, which rhc does not support (Core's convention gives an
-- existential kind * alone); GHC 9.4.7 accepts it.
module Main (main) where

data F = forall f. Functor f => MkF (f Int) (f Int -> String)

use :: F -> String
use (MkF v sh) = sh (fmap (+ 1) v)

main :: IO ()
main = putStrLn (use (MkF (Just 2) show))
