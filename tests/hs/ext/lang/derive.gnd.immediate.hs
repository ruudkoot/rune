-- GeneralizedNewtypeDeriving through a transparent box over an immediate: Id is given fewer arguments than its
-- parameter in its Functor instance, so Core to Mid boxes it, and its Num derived by the newtype strategy casts
-- Int's dictionary whole to Id Int's, which makes Id's box transparent: an Id Int is an Int in a register Mid types
-- as Id's (the RPtr sentence of docs/bytecode.md). GHC 9.4.7 prints the same.
module Main (main) where

newtype Id a = Id a deriving (Eq, Ord, Show, Num)

instance Functor Id where
  fmap f (Id a) = Id (f a)

runId :: Id a -> a
runId (Id a) = a

sumTo :: Id Int -> Id Int -> Id Int
sumTo acc 0 = acc
sumTo acc n = sumTo (acc + n) (n - 1)

main :: IO ()
main = do
  print (sumTo 0 100000)
  print (fmap (* 2) (Id 21 + 0))
  print (runId (fmap show (Id 3 * Id 4 :: Id Integer)))
  print [Id 'x', Id 'y']
  print (maximum (map Id [3, 1, 4, 1, 5 :: Int]))
