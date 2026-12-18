-- overlapping instances without pragmas, every one of them both
-- overlapping and overlappable under OverlappingInstances
module Main (main) where

class Name a where
  name :: a -> String

instance Name a where
  name _ = "something"

instance Name Bool where
  name _ = "a Bool"

instance Name [a] where
  name xs = "a list of " ++ show (length xs)

instance Name [Char] where
  name s = "the string " ++ s

main :: IO ()
main = do
  putStrLn (name ())
  putStrLn (name True)
  putStrLn (name [(), ()])
  putStrLn (name "abc")
