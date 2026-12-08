-- DefaultSignatures (the haskell2010 roadmap's M21b): a class's default method with a context of its own, `Show a`,
-- which the method's type has not, solved at each instance that takes the default: at Int by Int's instance, at a
-- list by the instance's own context; an instance that writes the method needs nothing. The method's own context
-- stays the default's too. GHC 9.4.7 prints the same.
module Main (main) where

class Describe a where
  describe :: a -> String
  default describe :: Show a => a -> String
  describe x = "<" ++ show x ++ ">"

  pairWith :: Eq b => a -> b -> b -> String
  default pairWith :: (Show a, Eq b) => a -> b -> b -> String
  pairWith x b c = show x ++ (if b == c then " same" else " differ")

data Hidden = Hidden

instance Describe Int

instance Show a => Describe [a]

instance Describe Hidden where
  describe _ = "hidden"
  pairWith _ _ _ = "none"

main :: IO ()
main = do
  putStrLn (describe (3 :: Int))
  putStrLn (describe "ab")
  putStrLn (describe Hidden)
  putStrLn (pairWith (4 :: Int) 'x' 'x')
  putStrLn (pairWith [True] () ())
  putStrLn (pairWith Hidden 1 (2 :: Int))
