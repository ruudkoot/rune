-- DeriveFunctor (the haskell2010 roadmap M21): fmap over the last parameter through a recursive type, a type
-- variable applied to it, a list, a tuple, a function's result, a newtype over a pair and a record; GHC 9.4.7
-- prints the same.
module Main (main) where

data Tree a = Leaf | Node (Tree a) a (Tree a) deriving (Show, Functor)

data Wrap f a = Wrap (f a) [a] (Int, a) (Int -> a) deriving (Functor)

newtype Pair b a = Pair (b, a) deriving (Show, Functor)

data R a = R { count :: Int, item :: Maybe a } deriving (Show, Functor)

unwrap :: Wrap Maybe a -> (Maybe a, [a], a, a)
unwrap (Wrap m xs (_, y) g) = (m, xs, y, g 0)

main :: IO ()
main = do
  print (fmap (* 2) (Node (Node Leaf 1 Leaf) 2 Leaf))
  print (unwrap (fmap show (Wrap (Just 1) [2, 3] (0, 4) (\n -> n + 5))))
  print (fmap length (Pair (True, "abc")))
  print (fmap not (R { count = 1, item = Just True }))
