-- Without RankNTypes, a type with `forall` inside it is not read: here
-- `forall` is a type variable, as the Report has it (4.1.2), and the `.`
-- after `forall a` ends the type. GHC 9.4.7 refuses it too.
module Main (main) where

both :: (forall a. a -> a) -> (Int, Bool)
both f = (f 1, f True)

main :: IO ()
main = print (both id)
