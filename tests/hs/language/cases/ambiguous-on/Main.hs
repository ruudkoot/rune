{-# LANGUAGE Haskell2010, TypeApplications, AllowAmbiguousTypes, ScopedTypeVariables #-}
-- AllowAmbiguousTypes (M24): a method whose type does not mention its
-- class's variable, and a signature whose context names a variable its
-- type does not, each used at a type argument
module Main (main) where

class Named a where
  name :: String

instance Named Bool where
  name = "Bool"

instance Named Int where
  name = "Int"

both :: forall a b. (Named a, Named b) => String
both = name @a ++ " and " ++ name @b

widthOf :: forall a. (Bounded a, Show a) => Int
widthOf = length (show (maxBound :: a))

main :: IO ()
main = do
  putStrLn (name @Bool)
  putStrLn (both @Int @Bool)
  print (widthOf @Int)
