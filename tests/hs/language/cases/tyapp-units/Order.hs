{-# LANGUAGE Haskell2010, ExplicitForAll #-}
-- The order of a signature's variables, in a module's interface (M24):
-- a client in another unit names them by it
module Order (pick, Tagged (..), retag, Default (..)) where

pick :: forall b a. a -> b -> Either a b
pick x _ = Left x

data Tagged t a = Tagged a deriving Show

retag :: Tagged s a -> Tagged t a
retag (Tagged x) = Tagged x

class Default a where
  def :: a
  defs :: forall n. Integral n => n -> [a]
  defs n = replicate (fromIntegral n) def

instance Default Bool where
  def = False
