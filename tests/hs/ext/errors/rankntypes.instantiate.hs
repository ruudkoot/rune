-- RankNTypes does not instantiate a type variable at a polytype: `id`
-- applied to a function of a polymorphic argument would be `id` at that
-- type, an impredicative instantiation (ImpredicativeTypes). GHC 9.4.7
-- refuses it too.
module Main (main) where

app :: (forall a. a -> a) -> Int
app f = f 3

main :: IO ()
main = print (id app (\x -> x))
