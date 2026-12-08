-- GeneralizedNewtypeDeriving: the instance is its field's type's, and T has none; GHC 9.4.7 refuses it too ("No
-- instance for (C T)").
module Main (main) where

class C a where
  c :: a -> String

data T = T

newtype N = N T deriving (C)

main :: IO ()
main = putStrLn (c (N T))
