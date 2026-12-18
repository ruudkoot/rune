-- a type with `forall` inside it in a module of 98: D11's hint names the
-- command line, which a module of 98 takes its extensions from
module Main (main) where

both :: (forall a. a -> a) -> (Int, Bool)
both f = (f 1, f True)

main :: IO ()
main = print (both id)
