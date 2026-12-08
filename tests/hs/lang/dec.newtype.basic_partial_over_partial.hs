-- rows: dec.newtype.instance
-- Report 4.2.3: a newtype's constructor in an expression and a pattern, where the newtype (App) is over another (St)
-- and an instance's head gives each fewer arguments than its parameters: App's values are St's, made and matched.
module Main (main) where

newtype St s a = St (s -> (a, s))

instance Monad (St s) where
  return a = St (\s -> (a, s))
  St m >>= k = St (\s -> case m s of (a, s') -> case k a of St m' -> m' s')

newtype App a = App (St Int a)

instance Monad App where
  return a = App (return a)
  App m >>= k = App (m >>= \a -> case k a of App m' -> m')

get :: St Int Int
get = St (\s -> (s, s))

put :: Int -> St Int ()
put n = St (\_ -> ((), n))

tick :: App Int
tick = App (get >>= \n -> put (n + 1) >>= \_ -> return n)

runApp :: App a -> Int -> (a, Int)
runApp (App (St f)) = f

loop :: Int -> Int -> App Int
loop 0 acc = return acc
loop k acc = tick >>= \n -> loop (k - 1) (acc + n)

main :: IO ()
main = print (runApp (loop 1000 0) 0)
