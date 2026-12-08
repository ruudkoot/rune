-- Classes of several parameters derived (MultiParamTypeClasses) where the class's parameters are bound with their
-- kinds (KindSignatures, the roadmap's M19a2): GND's `C [a]`, DerivingVia's `Convert Bool`, DeriveAnyClass's
-- `Describe Bool` over a data type of a kinded parameter, and GND's `Lift Int` at a class parameter of kind
-- `* -> *`, the newtype's parameter dropped; GHC 9.4.7 prints the same.
module Main (main) where

class C (a :: *) (b :: *) where
  op :: a -> b -> b

instance C [a] Char where
  op _ x = x

newtype T = T Char deriving newtype (C [a])

class Convert (a :: *) b where
  convert :: a -> b

instance Convert Bool Int where
  convert b = if b then 1 else 0

newtype Age = Age Int
  deriving (Convert Bool) via Int

class Show b => Describe a (b :: *) where
  describe :: a -> b -> String
  describe _ b = show b

data Wrap (a :: *) = Wrap a deriving (Show, Describe Bool)

class Lift a (f :: * -> *) where
  lift1 :: a -> f a

instance Lift Int Maybe where
  lift1 = Just

newtype L (a :: *) = L (Maybe a) deriving newtype (Lift Int)

main :: IO ()
main = do
  case (op "x" (T 'y'), convert True :: Age) of
    (T c, Age n) -> putStrLn (c : show n ++ describe True (Wrap 'w'))
  case lift1 (3 :: Int) :: L Int of
    L m -> print m
