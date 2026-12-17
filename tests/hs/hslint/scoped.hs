{-# LANGUAGE Haskell2010, ScopedTypeVariables, TypeApplications, InstanceSigs, AllowAmbiguousTypes #-}
-- The haskell2010 roadmap's M24: a signature's variables rigid while its
-- binding is checked, a `forall`'s in scope over it, a local signature
-- and a pattern's naming them; type arguments in the order the
-- signature writes; an instance's signature, its head's variables in
-- scope; a method whose type does not mention its class's variable
module Main (main) where

rev :: forall a. [a] -> [a]
rev xs = go xs []
  where
    go :: [a] -> [a] -> [a]
    go [] acc = acc
    go (y : ys) acc = go ys (y : acc)

swap :: forall b a. (a, b) -> (b, a)
swap (x, y) = (y, x)

firstOr :: forall e. e -> [e] -> e
firstOr d ys = case ys of
  [] -> d
  (z :: e) : _ -> z

class Named a where
  name :: String

instance Named Bool where
  name = "Bool"

newtype Box a = Box a

instance Show a => Show (Box a) where
  show :: Box a -> String
  show (Box x) = "Box " ++ inner
    where
      inner :: String
      inner = show (x :: a)

main :: IO ()
main = do
  print (rev [1, 2, 3 :: Int])
  print (swap @Bool @Char ('c', True))
  print (firstOr 'd' "xyz")
  putStrLn (name @Bool)
  print (Box (swap @Int @Char ('z', 4)))
