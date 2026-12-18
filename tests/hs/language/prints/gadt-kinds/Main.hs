{-# LANGUAGE Haskell2010, GADTSyntax, KindSignatures #-}
-- Declarations in GADT syntax, comments among their constructors, and
-- types given their kinds, `(t :: k)`: the prints compile to the module's
-- bytes, and the exact print is the module's text.
module Main (main) where

data Box (f :: * -> *) a where
  -- a field of the kind written
  Box :: (f :: * -> *) a -> Box f a

data Shape a where
  { Circle :: a -> Shape a    -- one field
  ; Rect, Skew :: a -> (a :: *) -> Shape a }
  deriving Show

newtype Wrap a where
  Wrap :: { unwrap :: (a :: *) } -> Wrap a

type Two a = ((,) :: * -> * -> *) a a

unBox :: Box (Maybe :: * -> *) Int -> (Maybe Int :: *)
unBox (Box m) = m

main :: IO ()
main = do
  print (unBox (Box (Just 3)))
  print [Circle 1, Rect 2 3, Skew 4 (5 :: Int)]
  print (unwrap (Wrap ('w', 'x') :: Wrap (Two Char)))
