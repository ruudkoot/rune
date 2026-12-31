-- Report 22: the modification time of a file from before 1970 is that time, and no error; only a file that is not there has none.
module Main (main) where

import Directory
import IO
import System
import Time

main :: IO ()
main = do
  writeFile "old" "1"
  _ <- system "TZ=UTC0 touch -t 196912310000 old"
  t <- getModificationTime "old"
  let c = toUTCTime t
  print (ctYear c, ctMonth c, ctDay c, ctHour c)
  r <- try (getModificationTime "none")
  putStrLn (either (\e -> if isDoesNotExistError e then "no such file" else "another error") (const "a time") r)
