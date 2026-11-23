MODULE RoffOutTest;
(* Tests of RoffOut: its output is the test's, compared with
   RoffOutTest.expected. More than a buffer's worth is written (8968
   bytes, with 1000 numbered lines), so it is flushed on the way. *)

IMPORT RoffOut;

VAR i: INTEGER; s: ARRAY 4 OF CHAR;

BEGIN
  RoffOut.String("String"); RoffOut.Ln;
  RoffOut.Char("C"); RoffOut.Ln;
  s := "abc"; RoffOut.Bytes(s, 2); RoffOut.Ln;
  RoffOut.Int(0); RoffOut.Char(" "); RoffOut.Int(7); RoffOut.Char(" ");
  RoffOut.Int(-7); RoffOut.Char(" "); RoffOut.Int(1234567890);
  RoffOut.Char(" "); RoffOut.Int(-10); RoffOut.Ln;
  RoffOut.Int(MAX(HUGEINT)); RoffOut.Char(" "); RoffOut.Int(MIN(HUGEINT));
  RoffOut.Ln;
  FOR i := 1 TO 1000 DO RoffOut.String("line "); RoffOut.Int(i); RoffOut.Ln END;
  RoffOut.Flush
END RoffOutTest.
