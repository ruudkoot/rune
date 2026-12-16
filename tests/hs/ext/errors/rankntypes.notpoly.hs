-- An argument of a polytype is checked against it, its variable rigid
-- (simplified subsumption): `not` is not a function of every type to
-- itself. GHC 9.4.7 refuses it too.
module Main (main) where

both :: (forall a. a -> a) -> (Int, Bool)
both f = (f 1, f True)

main :: IO ()
main = print (both not)
