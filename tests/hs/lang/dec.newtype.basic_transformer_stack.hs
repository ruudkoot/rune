-- rows: dec.newtype.instance
-- Report 4.2.3: a newtype's constructor in an expression and a pattern, where a newtype that an instance's head
-- gives fewer arguments than its parameters (MaybeT m) is over another such (RWST r w s m), itself over a third
-- (Identity): each one's values are the same made and matched at the others' types.
module Main (main) where

newtype Identity a = Identity { runIdentity :: a }

instance Monad Identity where
  return = Identity
  Identity a >>= f = f a

newtype MaybeT m a = MaybeT { runMaybeT :: m (Maybe a) }

instance Monad m => Monad (MaybeT m) where
  return a = MaybeT (return (Just a))
  MaybeT g >>= f = MaybeT (g >>= maybe (return Nothing) (runMaybeT . f))

liftM' :: Monad m => m a -> MaybeT m a
liftM' m = MaybeT (m >>= return . Just)

newtype RWST r w s m a = RWST { runRWST :: r -> s -> m (a, s, w) }

class Log w where
  none :: w
  plus :: w -> w -> w

instance Log [a] where
  none = []
  plus = (++)

instance (Log w, Monad m) => Monad (RWST r w s m) where
  return a = RWST (\_ s -> return (a, s, none))
  RWST g >>= f = RWST (\r s -> g r s >>= \(a, s', w) -> runRWST (f a) r s' >>= \(b, s'', w') -> return (b, s'', plus w w'))

getS :: (Log w, Monad m) => RWST r w s m s
getS = RWST (\_ s -> return (s, s, none))

putS :: (Log w, Monad m) => s -> RWST r w s m ()
putS s = RWST (\_ _ -> return ((), s, none))

guarded :: Int -> MaybeT (RWST String [String] Int Identity) Int
guarded limit = do
  s <- liftM' getS
  liftM' (putS (s + 1))
  t <- liftM' getS
  if t > limit then MaybeT (return Nothing) else return (s + t)

main :: IO ()
main = do
  let (r1, s1, w1) = runIdentity (runRWST (runMaybeT (guarded 10)) "m" 1)
  print (r1, s1, w1)
