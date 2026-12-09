{-# LANGUAGE Haskell2010, InstanceSigs, ScopedTypeVariables #-}
-- InstanceSigs (M24): a method's signature in an instance, its type there
-- up to its variables' names, the instance's head's variables named in
-- it, and its own `forall` over the binding under ScopedTypeVariables
module Main (main) where

newtype Box a = Box a

instance Show a => Show (Box a) where
  show :: Box a -> String
  show (Box x) = "Box " ++ show x

class Mappable f where
  mapIt :: (a -> b) -> f a -> f b

instance Mappable Box where
  mapIt :: forall c d. (c -> d) -> Box c -> Box d
  mapIt f (Box x) = Box (g x)
    where
      g :: c -> d
      g = f

main :: IO ()
main = do
  print (Box 'b')
  print (mapIt (+ 1) (Box (1 :: Int)))
