-- MultiParamTypeClasses: a type the deriving clause gives the class names the newtype's parameter that the class's
-- last argument takes, so no head holds both; GHC 9.4.7 refuses it too ("Cannot eta-reduce to an
-- instance of form").
module Main (main) where

class Holds a f where
  holds :: a -> f a -> Bool

instance Holds a [] where
  holds _ xs = not (null xs)

newtype L a = L [a] deriving (Holds a)

main :: IO ()
main = print (holds 'x' (L "y"))
