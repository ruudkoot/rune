{-# LANGUAGE Haskell2010, TypeApplications #-}
-- a method whose type does not mention its class's variable: refused
-- without AllowAmbiguousTypes (4.3.1)
module Main (main) where

class Named a where
  name :: String

instance Named Bool where
  name = "Bool"

main :: IO ()
main = putStrLn (name @Bool)
