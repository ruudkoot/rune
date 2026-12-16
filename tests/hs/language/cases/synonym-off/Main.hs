-- an instance at a type synonym, which TypeSynonymInstances expands
module Main (main) where

type List a = [a]

class Size a where
  size :: a -> Int

instance Size (List a) where
  size = length

main :: IO ()
main = print (size "four")
