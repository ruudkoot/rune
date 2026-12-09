{-# LANGUAGE Haskell2010 #-}
-- a method's signature in an instance, refused without InstanceSigs
module Main (main) where

newtype Box a = Box a

instance Show a => Show (Box a) where
  show :: Box a -> String
  show (Box x) = "Box " ++ show x

main :: IO ()
main = print (Box 'b')
