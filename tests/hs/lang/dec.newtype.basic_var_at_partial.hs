-- rows: dec.newtype.instance
-- Report 4.2.3: a newtype's constructor in an expression and a pattern, where the newtype (W f a) is over a type
-- variable's application, at another newtype (St Int) that an instance's head gives fewer arguments than its
-- parameters: W's values are the same made at St Int and matched in code polymorphic in f.
module Main (main) where

newtype St s a = St (s -> (a, s))

instance Monad (St s) where
  return a = St (\s -> (a, s))
  St m >>= k = St (\s -> case m s of (a, s') -> case k a of St m' -> m' s')

runSt :: St s a -> s -> (a, s)
runSt (St f) = f

newtype W f a = W (f a)

unW :: W f a -> f a
unW (W x) = x

instance Monad m => Monad (W m) where
  return a = W (return a)
  W m >>= k = W (m >>= \a -> unW (k a))

step :: St Int Int
step = St (\s -> (s + 1, s * 2)) >>= \a -> return (a * 10)

main :: IO ()
main = print (runSt (unW (W step >>= \a -> return (a + 1))) 20)
