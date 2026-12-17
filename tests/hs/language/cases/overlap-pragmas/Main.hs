{-# LANGUAGE Haskell2010, FlexibleInstances #-}
-- overlapping instances, the most specific chosen where its pragmas allow
module Main (main) where

class Name a where
  name :: a -> String

instance {-# OVERLAPPABLE #-} Name a where
  name _ = "something"

instance {-# OVERLAPPING #-} Name Bool where
  name _ = "a Bool"

instance {-# OVERLAPS #-} Name [a] where
  name xs = "a list of " ++ show (length xs)

instance Name [Char] where
  name s = "the string " ++ s

main :: IO ()
main = do
  putStrLn (name ())
  putStrLn (name True)
  putStrLn (name [(), ()])
  putStrLn (name "abc")
