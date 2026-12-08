{-# LANGUAGE Haskell2010, FunctionalDependencies, FlexibleInstances, FlexibleContexts, UndecidableInstances #-}
-- a lifting instance that breaks the coverage of a dependency that is not
-- full, `a -> b` of a class of three parameters: refused, since the
-- improvement it makes may not be confluent (Sulzmann et al. 2007, Def.
-- 13 and Example 18; D35)
module Main (main) where

class F a b c | a -> b where
  f :: a -> c -> b

instance F Int Bool Char where
  f _ _ = True

instance F a b Bool => F [a] [b] Bool where
  f xs c = map (\x -> f x c) xs

main :: IO ()
main = print (f (1 :: Int) 'c')
