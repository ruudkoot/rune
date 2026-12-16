{-# LANGUAGE Haskell2010, DefaultSignatures, ScopedTypeVariables #-}
-- A default signature's `forall` (M24b): under ScopedTypeVariables its
-- variables stand over its default, as a method's `forall`'s over a
-- default without one; named otherwise than the method's (`rewrap`), and
-- in another order, with a context on one (`label`). GHC 9.4.7 prints the
-- same, and refuses both without the `forall`.
module Main (main) where

class Wrap f where
  wrap :: a -> f a

  rewrap :: (a -> b) -> f a -> f b
  default rewrap :: forall x y. Functor f => (x -> y) -> f x -> f y
  rewrap g v = let h :: x -> y
                   h = g
               in fmap h v

  label :: Show b => a -> b -> f (a, String)
  default label :: forall b a. (Show b, Functor f) => a -> b -> f (a, String)
  label x t = let s :: b -> String
                  s = show
              in fmap (\y -> (y, s t)) (wrap x :: f a)

instance Wrap Maybe where
  wrap = Just

instance Wrap [] where
  wrap x = [x, x]

main :: IO ()
main = do
  print (rewrap (+ 1) (Just (1 :: Int)))
  print (rewrap show [True, False])
  print (label 'q' (3 :: Int) :: Maybe (Char, String))
  print (label () "s" :: [((), String)])
