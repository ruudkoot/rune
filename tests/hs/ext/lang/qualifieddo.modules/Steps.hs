-- QualifiedDo's operations for Main: a computation that logs its steps, of
-- no Monad instance; its `fail` stops it, the steps so far kept.
module Steps (Steps, (>>=), (>>), fail, step, done, runSteps) where

import Prelude hiding ((>>=), (>>), fail)

data Steps a = Steps [String] (Maybe a)

step :: String -> a -> Steps a
step s v = Steps [s] (Just v)

done :: a -> Steps a
done v = Steps [] (Just v)

(>>=) :: Steps a -> (a -> Steps b) -> Steps b
Steps l Nothing >>= _ = Steps l Nothing
Steps l (Just v) >>= k = case k v of Steps l' r -> Steps (l ++ l') r

(>>) :: Steps a -> Steps b -> Steps b
m >> k = m >>= \_ -> k

fail :: String -> Steps a
fail _ = Steps ["stopped"] Nothing

runSteps :: Show a => Steps a -> String
runSteps (Steps l r) = unwords l ++ " => " ++ maybe "nothing" show r
