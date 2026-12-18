{-# LANGUAGE Haskell2010, ExplicitForAll #-}
-- ExplicitForAll (M24): a signature's type may begin with `forall`, in a
-- binding, a class's method, an expression, a local binding; a variable
-- the `forall` leaves unused is the signature's still
module Main (main) where

pair :: forall b a. a -> b -> (a, b)
pair x y = (x, y)

class Box f where
  unbox :: forall a. f a -> a

newtype Id a = Id a

instance Box Id where
  unbox (Id x) = x

konst :: forall a b. a -> a
konst x = x

main :: IO ()
main = do
  print (pair 'x' True)
  print (unbox (Id (3 :: Int)))
  print ((id :: forall c. c -> c) 'y')
  let twice :: forall t. (t -> t) -> t -> t
      twice f = f . f
  print (twice (+ 1) (40 :: Int))
  print (konst "unused")
