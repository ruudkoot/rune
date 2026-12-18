{-# LANGUAGE Haskell2010, DefaultSignatures, ScopedTypeVariables #-}
-- DefaultSignatures (M21b) beside M24: a module that orders a signature's
-- variables takes a method's from its context first, and its default
-- signature's in the method's order, so that the method's type with a
-- context of its own is the method's (`label`); under ScopedTypeVariables
-- the class's variable stands over a default at its own signature (`tag`),
-- and a method's `forall` over a default without one (`twice`). GHC 9.4.7
-- prints the same.
module Main (main) where

class Tagged a where
  label :: Show c => b -> c -> a -> String
  default label :: (Show c, Show a) => b -> c -> a -> String
  label _ c x = show c ++ ":" ++ show x

  tag :: a -> String
  default tag :: Show a => a -> String
  tag x = let y :: a
              y = x
          in "<" ++ show y ++ ">"

  twice :: forall b. a -> b -> (b, b)
  twice _ v = let w :: b
                  w = v
              in (w, v)

instance Tagged Int

instance Tagged Bool where
  label _ _ b = if b then "yes" else "no"
  tag _ = "bool"

main :: IO ()
main = do
  putStrLn (label () 'c' (3 :: Int))
  putStrLn (label () 'c' True)
  putStrLn (tag (4 :: Int))
  putStrLn (tag False)
  print (twice (5 :: Int) 'z')
