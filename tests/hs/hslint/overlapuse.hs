{-# LANGUAGE Haskell2010, MultiParamTypeClasses, FlexibleInstances #-}
-- The haskell2010 roadmap's M22: two instances match the use, and
-- neither is more specific with a pragma that lets it stand for the
-- other: refused at the use, by the checker too
module Main (main) where

class C a b where
  f :: a -> b -> String

instance C Int a where
  f _ _ = "C Int a"

instance C a Bool where
  f _ _ = "C a Bool"

main :: IO ()
main = putStrLn (f (1 :: Int) True)
