-- An argument of a polytype with a context is checked with the context
-- given, and no other: `show` needs Show, which `Eq a =>` does not give.
-- GHC 9.4.7 refuses it too.
module Main (main) where

both :: (forall a. Eq a => a -> String) -> String
both f = f 'c' ++ f True

main :: IO ()
main = putStrLn (both show)
