{-# LANGUAGE Haskell2010, FlexibleInstances, FlexibleContexts #-}
-- an instance at [Char] and at Maybe Int, and a context of a type other
-- than a variable
module Main (main) where

class Describe a where
  describe :: a -> String

instance Describe [Char] where
  describe s = "the string " ++ s

instance Describe Char where
  describe c = "the character " ++ [c]

instance Describe (Maybe Int) where
  describe = maybe "nothing" show

both :: (Describe [a], Describe a) => a -> [a] -> String
both x xs = describe x ++ ", " ++ describe xs

main :: IO ()
main = do
  putStrLn (describe "hello")
  putStrLn (describe (Just (3 :: Int)))
  putStrLn (both 'a' "bc")
