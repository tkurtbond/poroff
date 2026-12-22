MODULE TroffRegsReqTest;
(* Tests of what TroffRegs does for the requests once their arguments
   are read: .nr, .nrf, .af, .watchn, \n, \g and the built-ins. It does
   what troff does for a document, req.tr, line by line, each .tm's
   line going to standard output, and troff's messages, with "; line
   N, file req.tr", to standard error. The expected output and errors
   are the reference troff's (191015-2e9b0c6, on Fedora, 2026-12-07) for
   that document, its .tm lines and its messages taken apart:

     .do xflag 3
     .nr a 5 2
     .tm \n+a \n-a \na \n+a \ga
     .af a i
     .tm \na \ga \n+a \n+a
     .af a I
     .tm \na \ga
     .af a a
     .tm \na \ga
     .af a A
     .tm \na \ga
     .af a 0001
     .tm \na \ga
     .af a 1
     .tm \na \ga
     .nr n -27 -3
     .af n a
     .tm \nn \n+n \n-n \gn
     .watchn a n
     .nr a 7 3
     .tm \n+a \n-n
     .af a 001
     .af a i
     .unwatchn a
     .nr a 8
     .tm \na
     .nrf f 1.5 0.25
     .watchn f
     .tm \n+f \gf \n-f \nf
     .nrf f 2
     .nr f 3
     .tm \nf \gf
     .nrf g -0.125 -1
     .tm \ng \n+g \n+g
     .tm \n[.warn] \gq \nq
     .warn reg
     .tm \n[.warn] \nr
     .af z 0000000000000000000000000000000000000000
     .tm \nz \gz

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, M := TroffMsg, N := TroffNames, R := TroffRegs;

VAR
  line: INTEGER;  (* the line of req.tr being done *)
  t: R.Chars;  (* the .tm line being made *)

PROCEDURE Where;
BEGIN
  RoffDiag.String("; line "); RoffDiag.Int(line);
  RoffDiag.String(", file req.tr")
END Where;

(* Begins line n, the request rq *)
PROCEDURE Rq(n: INTEGER; rq: ARRAY OF CHAR);
BEGIN
  line := n; N.lastrq := N.Make(rq); R.Clean(t)
END Rq;

PROCEDURE Sp;
BEGIN
  R.Put(t, ORD(" "))
END Sp;

(* \n, \n+ or \n- (f 0, 1 or -1) of name *)
PROCEDURE Nr(name: ARRAY OF CHAR; f: INTEGER);
BEGIN
  R.Interpolate(N.Make(name), f, t)
END Nr;

(* \g of name *)
PROCEDURE G(name: ARRAY OF CHAR);
VAR c: CHAR; n: INTEGER;
BEGIN
  R.FormatOf(N.Make(name), c, n);
  WHILE n > 0 DO R.Put(t, ORD(c)); DEC(n) END
END G;

(* .tm's line *)
PROCEDURE Tm;
VAR i: INTEGER;
BEGIN
  FOR i := 0 TO t.n - 1 DO Out.Char(CHR(t.c[i])) END;
  Out.Ln
END Tm;

(* .nr or .nrf name val inc, with no increment if noinc *)
PROCEDURE Set(name: ARRAY OF CHAR; val, inc: INTEGER; noinc: BOOLEAN);
VAR p: R.Reg;
BEGIN
  p := R.NrReg(N.Make(name), FALSE);
  R.SetValue(p, val, 0, FALSE);
  IF ~noinc THEN R.SetInc(p, inc, 0, FALSE) END;
  R.Watched(p)
END Set;

PROCEDURE SetF(name: ARRAY OF CHAR; val, inc: REAL; noinc: BOOLEAN);
VAR p: R.Reg;
BEGIN
  p := R.NrReg(N.Make(name), FALSE);
  R.SetValue(p, R.Trunc(val), val, TRUE);
  IF ~noinc THEN R.SetInc(p, R.Trunc(inc), inc, TRUE) END;
  R.Watched(p)
END SetF;

(* .af name, k as caseaf reads it *)
PROCEDURE Af(n: INTEGER; name: ARRAY OF CHAR; k: INTEGER);
BEGIN
  Rq(n, "af"); R.SetFormat(N.Make(name), k)
END Af;

BEGIN
  RoffDiag.SetName("troff");
  M.where := Where;
  Rq(2, "nr"); Set("a", 5, 2, FALSE);
  Rq(3, "tm"); Nr("a", 1); Sp; Nr("a", -1); Sp; Nr("a", 0); Sp; Nr("a", 1);
  Sp; G("a"); Tm;
  Af(4, "a", ORD("i"));
  Rq(5, "tm"); Nr("a", 0); Sp; G("a"); Sp; Nr("a", 1); Sp; Nr("a", 1); Tm;
  Af(6, "a", ORD("I"));
  Rq(7, "tm"); Nr("a", 0); Sp; G("a"); Tm;
  Af(8, "a", ORD("a"));
  Rq(9, "tm"); Nr("a", 0); Sp; G("a"); Tm;
  Af(10, "a", ORD("A"));
  Rq(11, "tm"); Nr("a", 0); Sp; G("a"); Tm;
  Af(12, "a", 4);
  Rq(13, "tm"); Nr("a", 0); Sp; G("a"); Tm;
  Af(14, "a", 1);
  Rq(15, "tm"); Nr("a", 0); Sp; G("a"); Tm;
  Rq(16, "nr"); Set("n", -27, -3, FALSE);
  Af(17, "n", ORD("a"));
  Rq(18, "tm"); Nr("n", 0); Sp; Nr("n", 1); Sp; Nr("n", -1); Sp; G("n"); Tm;
  Rq(19, "watchn"); R.SetWatch(N.Make("a"), TRUE); R.SetWatch(N.Make("n"), TRUE);
  Rq(20, "nr"); Set("a", 7, 3, FALSE);
  Rq(21, "tm"); Nr("a", 1); Sp; Nr("n", -1); Tm;
  Af(22, "a", 3);
  Af(23, "a", ORD("i"));
  Rq(24, "unwatchn"); R.SetWatch(N.Make("a"), FALSE);
  Rq(25, "nr"); Set("a", 8, 0, TRUE);
  Rq(26, "tm"); Nr("a", 0); Tm;
  Rq(27, "nrf"); SetF("f", 1.5, 0.25, FALSE);
  Rq(28, "watchn"); R.SetWatch(N.Make("f"), TRUE);
  Rq(29, "tm"); Nr("f", 1); Sp; G("f"); Sp; Nr("f", -1); Sp; Nr("f", 0); Tm;
  Rq(30, "nrf"); SetF("f", 2, 0, TRUE);
  Rq(31, "nr"); Set("f", 3, 0, TRUE);
  Rq(32, "tm"); Nr("f", 0); Sp; G("f"); Tm;
  Rq(33, "nrf"); SetF("g", -0.125, -1, FALSE);
  Rq(34, "tm"); Nr("g", 0); Sp; Nr("g", 1); Sp; Nr("g", 1); Tm;
  Rq(35, "tm"); Nr(".warn", 0); Sp; G("q"); Sp; Nr("q", 0); Tm;
  M.warn := M.WarnReg;
  Rq(37, "tm"); Nr(".warn", 0); Sp; Nr("r", 0); Tm;
  Af(38, "z", 40);
  Rq(39, "tm"); Nr("z", 0); Sp; G("z"); Tm
END TroffRegsReqTest.
