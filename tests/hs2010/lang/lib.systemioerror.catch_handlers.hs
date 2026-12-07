-- rows: lib.systemioerror.ioerror lib.systemioerror.usererror
-- Report 2010 42: userError makes an IOError of a string, which fail in IO raises; ioError raises an IOError in IO;
-- catch's handler receives any IOError raised in the action it protects, the most recent handler first, and none is
-- selective: f re-raises what it does not want, to the next outer handler, as 42's example of catch does. An
-- exception that leaves main is printed (on standard error, not compared) and the program exits (status 1, rhc's).
module Main (main) where

import Prelude hiding (catch, ioError, userError)
import qualified System.IO.Error as IO
import System.IO.Error (catch, ioError, userError, ioeGetErrorString, isUserError)

f :: IO [Int] -> IO [Int]
f g = catch g (\e -> if IO.isEOFError e then return [] else ioError e)

main :: IO ()
main = do
  a <- f (getLine >> return [1])
  b <- catch (f (ioError (userError "not EOF"))) (\e -> return [length (ioeGetErrorString e)])
  c <- f (return [2, 3])
  print (a, b, c)
  d <- catch (catch (ioError (userError "inner")) (\e -> ioError (userError (ioeGetErrorString e ++ " again"))))
             (\e -> return (ioeGetErrorString e))
  e <- catch (fail "by fail" >> return "no") (\x -> return (show (isUserError x, ioeGetErrorString x)))
  print (d, e)
  putStrLn "and out"
  _ <- ioError (userError "left main") :: IO ()
  putStrLn "not reached"
