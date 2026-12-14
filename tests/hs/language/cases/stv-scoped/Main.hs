{-# LANGUAGE Haskell2010, ScopedTypeVariables #-}
-- ScopedTypeVariables (M24): a signature's `forall` over its binding, a
-- pattern's signature binding a name, in a pattern guard too, an
-- instance's head over its methods, a class's variable and a method's
-- `forall` over its default
module Main (main) where

rev :: forall a. [a] -> [a]
rev xs = go xs []
  where
    go :: [a] -> [a] -> [a]
    go [] acc = acc
    go (y : ys) acc = go ys (y : acc)

firstOr :: forall e. e -> [e] -> e
firstOr d ys = case ys of
  [] -> d
  (z :: e) : _ -> z

pairUp :: [Int] -> [(Int, Int)]
pairUp = map (\(n :: k) -> let m :: k
                               m = n * 2
                           in (n, m))

firstJust :: [Maybe Int] -> Int
firstJust ms
  | Just (n :: i) : _ <- ms = let twice :: i
                                  twice = n + n
                              in twice
  | otherwise = 0

class Container f where
  empty :: f a
  insert :: a -> f a -> f a
  fromL :: forall a. [a] -> f a
  fromL xs = foldr ins empty xs
    where
      ins :: a -> f a -> f a
      ins = insert

newtype Stack a = Stack [a]

instance Container Stack where
  empty = Stack []
  insert x (Stack xs) = Stack (x : xs)

newtype Wrap a = Wrap a

instance Show a => Show (Wrap a) where
  show (Wrap x) = "Wrap " ++ inner
    where
      inner :: String
      inner = let y :: a
                  y = x
              in show y

depth :: Stack Char -> Int
depth (Stack s) = length s

main :: IO ()
main = do
  print (rev [1, 2, 3 :: Int])
  print (firstOr 'd' "xyz", firstOr 'd' "")
  print (pairUp [1, 2])
  print (depth (fromL "abc"))
  print (Wrap True)
  print (firstJust [Just 21, Nothing], firstJust [])
