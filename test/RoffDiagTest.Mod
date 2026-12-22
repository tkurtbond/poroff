MODULE RoffDiagTest;
(* Tests of RoffDiag: the messages go to standard error, compared with
   RoffDiagTest.errors. The numbers are as printf writes them with %d,
   %o and %x (%ld, %lo, %lx for a negative one) on Fedora, 2026-11-23.
   The last line of standard output is written through RoffOut and must
   be flushed by Exit. *)

IMPORT Out, RoffDiag, RoffOut;

VAR i: INTEGER;

BEGIN
  Out.String("ok   - before the messages"); Out.Ln;
  RoffDiag.SetName("tbl");
  RoffDiag.Begin; RoffDiag.String("can't open file "); RoffDiag.String("x.t");
  RoffDiag.Ln; RoffDiag.End;
  RoffDiag.Start; RoffDiag.String("no name: "); RoffDiag.Int(0);
  RoffDiag.Char(" "); RoffDiag.Int(-42); RoffDiag.Char(" ");
  RoffDiag.Int(MIN(HUGEINT)); RoffDiag.Char(" "); RoffDiag.Int(MAX(HUGEINT));
  RoffDiag.Ln; RoffDiag.End;
  RoffDiag.Start;
  RoffDiag.Octal(8, 0); RoffDiag.Char(" "); RoffDiag.Hex(255, 0);
  RoffDiag.Char(" "); RoffDiag.Octal(0, 0); RoffDiag.Char(" ");
  RoffDiag.Octal(7, 3); RoffDiag.Char(" "); RoffDiag.Hex(0ABH, 4);
  RoffDiag.Char(" "); RoffDiag.Hex(12345678H, 2); RoffDiag.Ln;
  RoffDiag.Octal(-1, 0); RoffDiag.Char(" "); RoffDiag.Hex(-1, 0); RoffDiag.Ln;
  RoffDiag.Octal(MIN(HUGEINT), 0); RoffDiag.Char(" ");
  RoffDiag.Hex(MIN(HUGEINT), 0); RoffDiag.Ln;
  RoffDiag.End;
  (* longer than the message buffer's first size, 256 *)
  RoffDiag.Begin;
  FOR i := 1 TO 30 DO RoffDiag.String("0123456789") END;
  RoffDiag.Ln; RoffDiag.End;
  RoffOut.String("ok   - flushed by Exit"); RoffOut.Ln;
  RoffDiag.Exit(0);
  Out.String("FAIL - Exit returned"); Out.Ln
END RoffDiagTest.
