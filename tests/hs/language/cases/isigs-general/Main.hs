{-# LANGUAGE Haskell2010, InstanceSigs #-}
-- an instance's signature more general than the method's type there,
-- which GHC takes: refused (M24's departure)
module Main (main) where

newtype Box a = Box a

class Size f where
  size :: f Int -> Int

instance Size Box where
  size :: Box b -> Int
  size _ = 1

main :: IO ()
main = print (size (Box (2 :: Int)))
