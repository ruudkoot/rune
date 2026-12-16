-- ExistentialQuantification: a record constructor that hides types, whose fields rhc does not support (the
-- haskell2010 roadmap refuses an existential's selectors, and rhc its record syntax whole); GHC 9.4.7 accepts
-- it.
module Main (main) where

data R = forall a. Show a => R { val :: a }

main :: IO ()
main = case R 'x' of R v -> print v
