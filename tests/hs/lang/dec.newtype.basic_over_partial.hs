-- Report 4.2.3: a newtype's constructor in an expression and a pattern, where the newtype (N) is over another (St)
-- that an instance's head gives fewer arguments than its parameters: N's field is St's value, unchanged both ways.
module Main (main) where

newtype St s a = St (s -> (a, s))

instance Monad (St s) where
  return a = St (\s -> (a, s))
  St m >>= k = St (\s -> case m s of (a, s') -> case k a of St m' -> m' s')

runSt :: St s a -> s -> (a, s)
runSt (St f) = f

newtype N = N (St Int Int)

unN :: N -> St Int Int
unN (N x) = x

mkN :: St Int Int -> N
mkN x = N x

step :: St Int Int
step = St (\s -> (s + 1, s * 2)) >>= \a -> return (a * 10)

main :: IO ()
main = print (runSt (unN (mkN step)) 20)
