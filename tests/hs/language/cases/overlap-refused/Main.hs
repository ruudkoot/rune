{-# LANGUAGE Haskell2010, MultiParamTypeClasses, FlexibleInstances #-}
-- two instances match `C Int Bool`, neither more specific than the other
module Main (main) where

class C a b where
  f :: a -> b -> String

instance C Int b where
  f _ _ = "C Int b"

instance C a Bool where
  f _ _ = "C a Bool"

main :: IO ()
main = putStrLn (f (1 :: Int) True)
