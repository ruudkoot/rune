{-# LANGUAGE Haskell2010, DefaultSignatures, ScopedTypeVariables #-}
-- a default signature's `forall` that leaves a variable it names unbound,
-- refused as GHC 9.4.7 refuses it ("Not in scope: type variable `b'")
module Main (main) where

class Wrap f where
  rewrap :: (a -> b) -> f a -> f b
  default rewrap :: forall a. Functor f => (a -> b) -> f a -> f b
  rewrap g v = fmap g v

instance Wrap Maybe

main :: IO ()
main = print (rewrap (+ 1) (Just (1 :: Int)))
