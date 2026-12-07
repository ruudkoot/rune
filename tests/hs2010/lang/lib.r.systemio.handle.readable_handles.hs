-- rows: lib.r.systemio.handle.open lib.r.systemio.handle.closed lib.r.systemio.std.open lib.r.systemio.openfile.mode lib.r.systemio.openfile.create lib.r.systemio.openfile.truncate lib.r.systemio.openfile.append lib.r.systemio.openfile.start lib.r.systemio.hclose.flush lib.r.systemio.hclose.twice lib.r.systemio.hclose.others lib.r.systemio.hfilesize lib.r.systemio.hisopen lib.r.systemio.hisclosed lib.r.systemio.hisreadable lib.r.systemio.hiswritable lib.r.systemio.hisseekable lib.r.systemio.hsetbuffering lib.r.systemio.hsetbuffering.size lib.r.systemio.hgetbuffering
-- Report 2010 41.2, 41.3, 41.4.1, 41.4.3, 41.4.5: stdin, stdout and stderr open at the start; openFile creates a missing file for
-- output (it exists once written: 41.3.1 lets an empty one go), truncates in WriteMode, appends in AppendMode
-- and starts other modes at the beginning; each mode's readable and writable; open and closed across a handle's life, a file seekable in ReadMode, WriteMode and
-- ReadWriteMode (AppendMode's is the implementation's); hClose flushes, a second hClose is
-- no error and every other operation on a closed handle fails; hFileSize in bytes of an ASCII file;
-- hSetBuffering read back by hGetBuffering (BlockBuffering Nothing a size of the implementation's).
-- Haskell 2010 has no Directory: the file's existence is seen by opening it for reading, and it is left behind.
module Main (main) where

import System.IO
import System.IO.Error

failed :: IO a -> IO Bool
failed act = try act >>= return . either (const True) (const False)

preds :: Handle -> IO [Bool]
preds h = sequence [hIsOpen h, hIsClosed h, hIsReadable h, hIsWritable h]

isBlock :: BufferMode -> Bool
isBlock (BlockBuffering _) = True
isBlock _ = False

main :: IO ()
main = do
  stds <- mapM hIsOpen [stdin, stdout, stderr]
  print stds
  w <- openFile "new.txt" WriteMode
  pw <- preds w
  sw <- hIsSeekable w
  print (pw, sw)
  hSetBuffering w (BlockBuffering (Just 64))
  b1 <- hGetBuffering w
  hSetBuffering w LineBuffering
  b2 <- hGetBuffering w
  hSetBuffering w NoBuffering
  b3 <- hGetBuffering w
  hSetBuffering w (BlockBuffering Nothing)
  b4 <- hGetBuffering w
  print (b1, b2, b3, isBlock b4)
  hPutStr w "hello\nworld"
  hClose w
  pc <- preds' w
  c <- exists "new.txt"
  print (pc, c)
  s1 <- readFile "new.txt"
  print s1
  hClose w
  others <- mapM failed [hGetChar w >> return (), hGetLine w >> return (), hLookAhead w >> return (), hGetContents w >> return (),
                         hPutChar w 'c', hPutStr w "s", hPrint w (), hFileSize w >> return (), hIsEOF w >> return (),
                         hSetBuffering w NoBuffering, hGetBuffering w >> return (), hFlush w, hGetPosn w >> return (),
                         hSeek w AbsoluteSeek 0, hReady w >> return (), hWaitForInput w 0 >> return (),
                         hIsReadable w >> return (), hIsWritable w >> return (), hIsSeekable w >> return ()]
  print others
  r <- openFile "new.txt" ReadMode
  pr <- preds r
  sr <- hIsSeekable r
  sz <- hFileSize r
  c1 <- hGetChar r
  print (pr, sr, sz, c1)
  hClose r
  a <- openFile "new.txt" AppendMode
  pa <- preds a
  hPutStr a "!"
  hClose a
  s2 <- readFile "new.txt"
  print (pa, s2)
  rw <- openFile "new.txt" ReadWriteMode
  prw <- preds rw
  srw <- hIsSeekable rw
  c2 <- hGetChar rw
  hClose rw
  print (prw, srw, c2)
  t <- openFile "new.txt" WriteMode
  hPutStr t "z"
  hClose t
  s3 <- readFile "new.txt"
  print (s3, length s3)
  where preds' h = sequence [hIsOpen h, hIsClosed h]

exists :: FilePath -> IO Bool
exists f = catch (openFile f ReadMode >>= hClose >> return True) (\e -> if isDoesNotExistError e then return False else ioError e)
