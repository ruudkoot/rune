-- KindSignatures: a type in parentheses may be given its kind, `(t :: k)`,
-- wherever a type is written: a signature, a field, a synonym's right
-- side, a constructor's signature in GADT syntax, a context, an instance's
-- head and an expression's signature. The kind is checked against the
-- type's (4.6); the type is the type itself. GHC 9.4.7 prints the same.
module Main (main) where

data Box f a = Box (f a)

newtype Apply f a = Apply { unApply :: (f :: * -> *) (a :: *) }

type Two a = ((,) :: * -> * -> *) a a

data Shape a where
  Circle :: (a :: *) -> Shape a
  Rect :: a -> a -> (Shape :: * -> *) a

class Container (f :: * -> *) where
  toList :: f a -> [(a :: *)]

newtype Stack a = Stack [a]

instance Container (Stack :: * -> *) where
  toList (Stack xs) = xs

instance Show (a :: *) => Show (Stack (a :: *)) where
  show (Stack xs) = "Stack " ++ show xs

unBox :: Box (Maybe :: * -> *) Int -> (Maybe Int :: *)
unBox (Box m) = m

pair :: (Show (a :: *), Eq a) => a -> Two a -> String
pair x (y, z) = show (x == y, z)

area :: Shape Int -> Int
area (Circle r) = 3 * r * r
area (Rect w h) = w * h

main :: IO ()
main = do
  print (unBox (Box (Just 3)))
  print (Stack "b", unApply (Apply "ap" :: Apply ([] :: * -> *) Char))
  putStrLn (pair 'x' ('x', 'y'))
  print (map area [Circle 2, Rect 3 4])
  print (toList (Stack [1, 2 :: Int]), (Nothing :: (Maybe :: * -> *) Int))
